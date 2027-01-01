import SwiftUI
import UIKit
import UniformTypeIdentifiers
import WidgetKit

/// Notices early when WidgetPad was only opened to pass a tap on, so the script list never flashes up.
final class Launch: NSObject, UIApplicationDelegate, ObservableObject {
    @Published var passing = false
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if options.urlContexts.contains(where: { $0.url.scheme == "widgetpad" && $0.url.host == "open" }) { passing = true }
        return UISceneConfiguration(name: nil, sessionRole: session.role)
    }
}

@main struct WidgetPadApp: App {
    @UIApplicationDelegateAdaptor(Launch.self) private var launch
    @Environment(\.scenePhase) private var phase
    init() {
        Trace.startApp(); Trace.add("app: launched")
        #if targetEnvironment(simulator)
        if UserDefaults.standard.bool(forKey: "seedsteps") { Health.seed() }
        #endif
        if Store.scripts().isEmpty { try? Store.write("Hello", sample) }
    }
    var body: some Scene {
        WindowGroup {
            ScriptList().tint(.orange)
                .overlay { if launch.passing { Color(uiColor: .systemBackground).ignoresSafeArea() } }
                .onOpenURL(perform: pass)
                .onChange(of: phase, initial: true) { _, p in
                    Trace.add("app: \(p)")
                    if p == .background { launch.passing = false }
                }
        }
    }
    private func pass(_ u: URL) {
        Trace.add("app: got \(u.scheme ?? "") link")
        guard let x = Links.unwrap(u), x.scheme != "widgetpad" else { launch.passing = false; return }
        launch.passing = true
        UIApplication.shared.open(x) { ok in Trace.add("app: passed on \(x.scheme ?? ""), \(ok ? "opened" : "failed")"); if !ok { launch.passing = false } }
    }
}

let sample = """
// A first widget. Tap Run to preview it.
const w = new ListWidget();
w.backgroundColor = new Color("#FF9500");
const t = w.addText("It works");
t.font = Font.boldSystemFont(28);
t.textColor = Color.white();
w.addSpacer(6);
const d = w.addText(config.widgetFamily || "preview");
d.textColor = Color.white();

if (config.runsInWidget) Script.setWidget(w);
else await w.presentLarge();
Script.complete();
"""

let tapTest = """
// Put this in a large widget. Each row opens apps in a different way.
// Choose the row that works in Settings & Help > Open Apps.
const ways = [["direct", "Direct"], ["background", "Direct 2"], ["widget", "Direct 3"], ["system", "Direct 4"], ["app", "Through WidgetPad"]];
const apps = [["Weather", "weather://"], ["Calendar", "calshow://"], ["Health", "x-apple-health://"]];
const back = Color.dynamic(Color.white(), new Color("#1C1C1E")), tile = Color.dynamic(new Color("#F2F2F7"), new Color("#2C2C2E"));
const text = Color.dynamic(new Color("#111113"), new Color("#F5F5F7"));
const w = new ListWidget();
w.backgroundColor = back;
w.setPadding(14, 16, 14, 16);
for (const [way, name] of ways) {
  const t = w.addText(name);
  t.font = Font.semiboldSystemFont(11);
  t.textColor = Color.gray();
  w.addSpacer(4);
  const row = w.addStack();
  row.spacing = 8;
  for (const [app, link] of apps) {
    const c = row.addStack();
    c.size = new Size(100, 34);
    c.backgroundColor = tile;
    c.cornerRadius = 10;
    c.centerAlignContent();
    c.url = link;
    c.tapMethod = way;
    const a = c.addText(app);
    a.font = Font.mediumSystemFont(13);
    a.textColor = text;
  }
  w.addSpacer();
}
if (config.runsInWidget) Script.setWidget(w);
else await w.presentLarge();
Script.complete();
"""

struct ScriptList: View {
    @State private var names = Store.scripts()
    @State private var path: [String] = []
    @State private var search = ""
    @State private var slots = Slots.read()
    @State private var opened = false
    @State private var importing = false
    @State private var showingHelp = false
    @State private var renaming: String?
    @State private var deleting: String?
    @State private var newName = ""
    @State private var problem: String?

    private var shown: [String] { search.isEmpty ? names : names.filter { $0.localizedCaseInsensitiveContains(search) } }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if Store.group == nil {
                    Section {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Widgets Can't Read Scripts").font(.headline)
                                Text("This certificate has no App Group. Sign the app with one that does.").font(.subheadline).foregroundStyle(.secondary)
                            }
                        } icon: { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
                    }
                }
                Section {
                    ForEach(shown, id: \.self) { n in
                        NavigationLink(value: n) { ScriptRow(name: n, slots: Slots.all.filter { slots[$0] == n }) }
                            .swipeActions {
                                Button("Delete", systemImage: "trash") { deleting = n }.tint(.red)
                                Button("Rename", systemImage: "pencil") { newName = n; renaming = n }.tint(.indigo)
                            }
                            .contextMenu {
                                Menu("Use in Widget", systemImage: "square.grid.2x2") {
                                    ForEach(Slots.all, id: \.self) { s in
                                        Button { Slots.set(s, slots[s] == n ? nil : n); reload() } label: {
                                            if slots[s] == n { Label("Widget \(s)", systemImage: "checkmark") } else { Text(slots[s].map { "Widget \(s) (\($0))" } ?? "Widget \(s)") }
                                        }
                                    }
                                }
                                Button("Rename", systemImage: "pencil") { newName = n; renaming = n }
                                Button("Duplicate", systemImage: "plus.square.on.square") { duplicate(n) }
                                ShareLink(item: Store.file(n))
                                Divider()
                                Button("Delete", systemImage: "trash", role: .destructive) { deleting = n }
                            }
                    }
                }
            }
            .overlay {
                if names.isEmpty {
                    ContentUnavailableView {
                        Label("No Scripts", systemImage: "curlybraces")
                    } description: { Text("Scripts you add appear here and can be used as widgets.") } actions: {
                        Button("New Script") { create("Untitled", "") }.buttonStyle(.borderedProminent)
                    }
                } else if shown.isEmpty { ContentUnavailableView.search(text: search) }
            }
            .searchable(text: $search, prompt: "Search")
            .navigationTitle("Scripts")
            .navigationDestination(for: String.self) { Editor(name: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Settings and Help", systemImage: "gearshape") { showingHelp = true } }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("New Script", systemImage: "square.and.pencil") { create("Untitled", "") }
                        Button("New from Clipboard", systemImage: "doc.on.clipboard") { paste() }
                        Button("Import from Files", systemImage: "folder") { importing = true }
                    } label: { Label("Add", systemImage: "plus") }
                }
            }
            .sheet(isPresented: $showingHelp) { HelpSheet() }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.javaScript, .plainText, .text], allowsMultipleSelection: true) { r in
                for u in (try? r.get()) ?? [] {
                    let ok = u.startAccessingSecurityScopedResource()
                    defer { if ok { u.stopAccessingSecurityScopedResource() } }
                    if let t = try? String(contentsOf: u, encoding: .utf8) { try? Store.write(Store.unusedName(u.deletingPathExtension().lastPathComponent), t) }
                    else { problem = "“\(u.lastPathComponent)” couldn't be read." }
                }
                reload()
            }
            .alert("Rename Script", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField("Name", text: $newName)
                Button("Cancel", role: .cancel) {}
                Button("Rename") { rename() }
            } message: { Text("Script Picker widgets using this script will need it chosen again.") }
            .confirmationDialog("Delete “\(deleting ?? "")”?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
                Button("Delete Script", role: .destructive) { if let d = deleting { Store.delete(d); for (k, v) in slots where v == d { Slots.set(k, nil) } }; reload() }
            } message: { Text("Widgets using this script will stop working. This can't be undone.") }
            .alert("Something Went Wrong", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) { Button("OK") {} } message: { Text(problem ?? "") }
            .onAppear {
                reload()
                if let n = UserDefaults.standard.string(forKey: "open"), !opened { opened = true; path = [n] }  // used by the screenshot job
            }
        }
    }
    private func reload() { withAnimation { names = Store.scripts(); slots = Slots.read() }; WidgetCenter.shared.reloadAllTimelines() }
    private func create(_ base: String, _ text: String) {
        let n = Store.unusedName(base)
        do { try Store.write(n, text); reload(); path = [n] } catch { problem = error.localizedDescription }
    }
    private func paste() {
        guard let t = UIPasteboard.general.string, !t.isEmpty else { problem = "There's no text on the clipboard."; return }
        create("Pasted Script", t)
    }
    private func duplicate(_ n: String) {
        try? Store.write(Store.unusedName(n), Store.read(n) ?? ""); reload()
    }
    private func rename() {
        guard let old = renaming, !Store.clean(newName).isEmpty, Store.clean(newName) != old else { return }
        do { try Store.rename(old, newName); for (k, v) in slots where v == old { Slots.set(k, Store.clean(newName)) } } catch { problem = "A script with that name already exists." }
        reload()
    }
}

struct ScriptRow: View {
    let name: String
    var slots: [String] = []
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "curlybraces").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 30, height: 30).background(Color.orange.gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(name).lineLimit(1)
                if let d = (try? FileManager.default.attributesOfItem(atPath: Store.file(name).path))?[.modificationDate] as? Date {
                    Text(d, format: .relative(presentation: .named)).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            if !slots.isEmpty { Spacer(); Text("Widget \(slots.joined(separator: ", "))").font(.subheadline).foregroundStyle(.secondary) }
        }
    }
}

struct HelpSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var method = Links.method
    @State private var added = false
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Open Apps", selection: $method) { ForEach(TapMethod.allCases, id: \.self) { Text($0.title).tag($0) } }
                        .onChange(of: method) { _, v in Links.method = v; WidgetCenter.shared.reloadAllTimelines() }
                    Button(added ? "Tap Test Added" : "Add Tap Test Script") { try? Store.write("Tap Test", tapTest); added = true }.disabled(added)
                } header: { Text("Widget Taps") } footer: { Text("Direct opens the other app without showing WidgetPad. If a tap does nothing, show the Tap Test script in a large widget, see which row works, and choose it here.") }
                Section("Add a Widget") {
                    Label("Run the script once and allow any access it asks for.", systemImage: "play.fill")
                    Label("Touch and hold the script, then tap Use in Widget and choose Widget A.", systemImage: "square.grid.2x2")
                    Label("Touch and hold the Home Screen, then tap Edit and Add Widget.", systemImage: "plus.square")
                    Label("Choose WidgetPad, then swipe to Widget A in the size you want.", systemImage: "hand.draw")
                }
                Section {
                    LabeledContent("Widget Access", value: Store.group == nil ? "Unavailable" : "On")
                    NavigationLink("Widget Log") {
                        ScrollView { Text(Trace.read()).font(.caption2.monospaced()).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding() }
                            .navigationTitle("Widget Log").navigationBarTitleDisplayMode(.inline)
                            .toolbar { ShareLink(item: Trace.read()) }
                    }
                    LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
                } footer: { if let g = Store.group { Text("Shared through \(g.name).") } }
            }
            .navigationTitle("Settings & Help").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

struct Preview: Identifiable { let id = UUID(); let out: Output; let family: String; let done: () -> Void }

final class AppHost: ObservableObject, ScriptHost {
    @Published var preview: Preview?
    func present(_ out: Output, family: String, done: @escaping () -> Void) { preview = Preview(out: out, family: family, done: done) }
    func open(_ url: URL) { UIApplication.shared.open(url) }
    func alert(_ p: Obj, done: @escaping (Obj) -> Void) {
        let a = UIAlertController(title: p["title"] as? String, message: p["message"] as? String, preferredStyle: .alert)
        for f in p["fields"] as? [Obj] ?? [] { a.addTextField { $0.placeholder = f["p"] as? String; $0.text = f["t"] as? String } }
        let values = { [weak a] in (a?.textFields ?? []).map { $0.text ?? "" } }
        let actions = p["actions"] as? [String] ?? []
        for (i, t) in actions.enumerated() { a.addAction(UIAlertAction(title: t, style: .default) { _ in done(["index": i, "values": values()]) }) }
        let cancel = p["cancel"] as? String
        if cancel != nil || actions.isEmpty { a.addAction(UIAlertAction(title: cancel ?? "OK", style: .cancel) { _ in done(["index": -1, "values": values()]) }) }
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var top = scene?.windows.first(where: \.isKeyWindow)?.rootViewController
        while let next = top?.presentedViewController { top = next }
        if let top { top.present(a, animated: true) } else { done(["index": -1, "values": [String]()]) }
    }
}

struct Editor: View {
    let name: String
    @StateObject private var host = AppHost()
    @State private var text = ""
    @State private var saved = ""
    @State private var running = false
    @State private var log: String?
    @State private var runner: ScriptRunner?

    var body: some View {
        CodeView(text: $text)
            .ignoresSafeArea(.container, edges: .bottom)
            .navigationTitle(name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Log", systemImage: "text.alignleft") { log = Store.widgetLog(name).map { "LAST WIDGET RUN\n" + $0 } ?? "This script hasn't run in a widget yet." }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if running { ProgressView() } else { Button("Run", systemImage: "play.fill", action: run).keyboardShortcut("r") }
                }
            }
            .onAppear { text = Store.read(name) ?? ""; saved = text; if UserDefaults.standard.bool(forKey: "autorun") { run() } }
            .onDisappear(perform: save)
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in save() }
            .sheet(item: $host.preview, onDismiss: nil) { p in PreviewSheet(preview: p).onDisappear(perform: p.done) }
            .sheet(isPresented: Binding(get: { log != nil }, set: { if !$0 { log = nil } })) {
                NavigationStack {
                    ScrollView { Text(log ?? "").font(.footnote.monospaced()).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding() }
                        .navigationTitle("Log").navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .topBarLeading) { ShareLink(item: log ?? "") }
                            ToolbarItem(placement: .confirmationAction) { Button("Done") { log = nil } }
                        }
                }.presentationDetents([.medium, .large])
            }
    }
    private func save() {
        guard text != saved, FileManager.default.fileExists(atPath: Store.file(name).path) else { return }
        try? Store.write(name, text); saved = text
        WidgetCenter.shared.reloadAllTimelines()
    }
    private func run() {
        save(); running = true
        let r = ScriptRunner(inWidget: false, host: host)
        runner = r
        Task { @MainActor in
            let out = await r.run(name: name, source: text, family: "large", param: nil)
            running = false; runner = nil
            if out.error != nil || !out.log.isEmpty { log = out.log } else if out.root != nil { host.present(out, family: "large") {} }
        }
    }
}

struct PreviewSheet: View {
    let preview: Preview
    @State private var family: String
    @Environment(\.dismiss) private var dismiss
    init(preview: Preview) { self.preview = preview; _family = State(initialValue: preview.family) }

    var body: some View {
        NavigationStack {
            GeometryReader { g in
                let fit = min(364, g.size.width - 40, family == "extraLarge" ? (g.size.height - 40) / 1.63 : .infinity)
                let s = size(364)
                ScriptWidgetView(out: preview.out, inWidget: false)
                    .frame(width: s.width, height: s.height)
                    .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .shadow(color: .black.opacity(0.12), radius: 18, y: 8)
                    .scaleEffect(fit / 364)
                    .position(x: g.size.width / 2, y: g.size.height / 2)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .safeAreaInset(edge: .bottom) {
                Picker("Size", selection: $family) {
                    Text("Small").tag("small"); Text("Medium").tag("medium"); Text("Large").tag("large"); Text("Extra Large").tag("extraLarge")
                }.pickerStyle(.segmented).padding()
            }
            .navigationTitle("Preview").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
    private func size(_ w: CGFloat) -> CGSize {
        switch family { case "small": return CGSize(width: w * 0.467, height: w * 0.467); case "medium": return CGSize(width: w, height: w * 0.467)
        case "extraLarge": return CGSize(width: w, height: w * 1.63); default: return CGSize(width: w, height: w * 1.05) }
    }
}

/// Code editor with system colours. Smart quotes and autocorrect are off, because they break code.
struct CodeView: UIViewRepresentable {
    @Binding var text: String
    func makeUIView(context: Context) -> UITextView {
        let v = UITextView()
        v.font = Coordinator.font
        v.autocorrectionType = .no; v.autocapitalizationType = .none; v.spellCheckingType = .no
        v.smartQuotesType = .no; v.smartDashesType = .no; v.smartInsertDeleteType = .no
        v.alwaysBounceVertical = true; v.keyboardDismissMode = .interactive
        v.textContainerInset = UIEdgeInsets(top: 12, left: 12, bottom: 40, right: 12)
        v.isFindInteractionEnabled = true
        v.delegate = context.coordinator
        v.inputAccessoryView = context.coordinator.keys(for: v)
        return v
    }
    func updateUIView(_ v: UITextView, context: Context) {
        context.coordinator.parent = self
        if v.text != text { v.text = text; context.coordinator.colour(v) }
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UITextViewDelegate {
        static let font = UIFont.monospacedSystemFont(ofSize: 14, weight: .regular)
        private static let rules: [(NSRegularExpression, UIColor)] = [
            ("\\b(const|let|var|function|return|if|else|for|while|of|in|new|await|async|try|catch|finally|throw|class|extends|switch|case|break|continue|default|typeof|true|false|null|undefined|this)\\b", .systemPink),
            ("\\b[0-9]+(\\.[0-9]+)?\\b", .systemBlue),
            ("\\b[A-Z][A-Za-z0-9]*\\b", .systemPurple),
            ("\"(?:[^\"\\\\\\n]|\\\\.)*\"|'(?:[^'\\\\\\n]|\\\\.)*'|`(?:[^`\\\\]|\\\\.)*`", .systemRed),
            ("(?m)(?<![:\"'/])//.*$|/\\*[\\s\\S]*?\\*/", .systemGray),
        ].compactMap { p, c in (try? NSRegularExpression(pattern: p)).map { ($0, c) } }
        var parent: CodeView
        private var pending: DispatchWorkItem?
        init(_ p: CodeView) { parent = p }

        func textViewDidChange(_ v: UITextView) {
            parent.text = v.text
            pending?.cancel()
            let work = DispatchWorkItem { [weak self, weak v] in if let v, v.markedTextRange == nil { self?.colour(v) } }
            pending = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
        }
        func colour(_ v: UITextView) {
            let s = v.textStorage, all = NSRange(location: 0, length: s.length)
            s.beginEditing()
            s.setAttributes([.font: Self.font, .foregroundColor: UIColor.label], range: all)
            if s.length < 80_000 {
                let t = s.string
                for (r, c) in Self.rules { r.enumerateMatches(in: t, range: all) { m, _, _ in if let m { s.addAttribute(.foregroundColor, value: c, range: m.range) } } }
            }
            s.endEditing()
            v.typingAttributes = [.font: Self.font, .foregroundColor: UIColor.label]
        }
        func keys(for v: UITextView) -> UIToolbar {
            let bar = UIToolbar(frame: CGRect(x: 0, y: 0, width: 390, height: 44))
            bar.autoresizingMask = .flexibleWidth
            let insert = { [weak v] (k: String) in UIBarButtonItem(primaryAction: UIAction(title: k == "  " ? "tab" : k) { _ in v?.insertText(k) }) }
            bar.items = ["  ", "{", "}", "(", ")", "=", "\"", ";"].map(insert) + [.flexibleSpace(),
                UIBarButtonItem(primaryAction: UIAction(title: "", image: UIImage(systemName: "keyboard.chevron.compact.down")) { [weak v] _ in v?.resignFirstResponder() })]
            return bar
        }
    }
}
