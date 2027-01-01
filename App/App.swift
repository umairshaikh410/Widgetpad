import SwiftUI
import UIKit
import UniformTypeIdentifiers
import WidgetKit

@main struct WidgetPadApp: App {
    init() {
        if Store.scripts().isEmpty { try? Store.write("Hello", sample) }
    }
    var body: some Scene { WindowGroup { ScriptList() } }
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

struct ScriptList: View {
    @State private var names = Store.scripts()
    @State private var path: [String] = []
    @State private var importing = false
    @State private var renaming: String?
    @State private var newName = ""
    @State private var problem: String?

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    ForEach(names, id: \.self) { n in
                        NavigationLink(n, value: n)
                            .contextMenu { Button("Rename", systemImage: "pencil") { newName = n; renaming = n } }
                    }
                    .onDelete { set in set.map { names[$0] }.forEach(Store.delete); reload() }
                } footer: {
                    if let g = Store.group { Text("Widgets can read these scripts (\(g.name)).") }
                    else { Text("Widgets can't read these scripts, because this certificate has no App Group.").foregroundStyle(.red) }
                }
            }
            .overlay { if names.isEmpty { ContentUnavailableView("No Scripts", systemImage: "curlybraces", description: Text("Tap + to add one.")) } }
            .navigationTitle("Scripts")
            .navigationDestination(for: String.self) { Editor(name: $0) }
            .toolbar {
                Menu {
                    Button("New Script", systemImage: "doc.badge.plus") { create("Untitled", "") }
                    Button("New from Clipboard", systemImage: "doc.on.clipboard") { create("Pasted Script", UIPasteboard.general.string ?? "") }
                    Button("Import Files", systemImage: "folder") { importing = true }
                } label: { Label("Add", systemImage: "plus") }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.javaScript, .plainText, .text], allowsMultipleSelection: true) { r in
                for u in (try? r.get()) ?? [] {
                    let ok = u.startAccessingSecurityScopedResource()
                    defer { if ok { u.stopAccessingSecurityScopedResource() } }
                    if let t = try? String(contentsOf: u, encoding: .utf8) { try? Store.write(Store.unusedName(u.deletingPathExtension().lastPathComponent), t) }
                    else { problem = "Could not read \(u.lastPathComponent)." }
                }
                reload()
            }
            .alert("Rename Script", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField("Name", text: $newName)
                Button("Cancel", role: .cancel) {}
                Button("Rename") {
                    if let old = renaming, !Store.clean(newName).isEmpty, old != newName {
                        do { try Store.rename(old, newName) } catch { problem = "A script with that name already exists." }
                        reload()
                    }
                }
            } message: { Text("Widgets using this script will need it picked again.") }
            .alert("Something Went Wrong", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) { Button("OK") {} } message: { Text(problem ?? "") }
            .onAppear(perform: reload)
        }
    }
    private func reload() { names = Store.scripts(); WidgetCenter.shared.reloadAllTimelines() }
    private func create(_ base: String, _ text: String) {
        let n = Store.unusedName(base)
        do { try Store.write(n, text); reload(); path = [n] } catch { problem = error.localizedDescription }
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
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("Log", systemImage: "text.alignleft") { log = Store.widgetLog(name).map { "LAST WIDGET RUN\n" + $0 } ?? "This script hasn't run in a widget yet." }
                    Button("Run", systemImage: "play.fill", action: run).disabled(running)
                }
            }
            .onAppear { text = Store.read(name) ?? ""; saved = text }
            .onDisappear(perform: save)
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in save() }
            .sheet(item: $host.preview, onDismiss: nil) { p in PreviewSheet(preview: p).onDisappear(perform: p.done) }
            .sheet(isPresented: Binding(get: { log != nil }, set: { if !$0 { log = nil } })) {
                NavigationStack {
                    ScrollView { Text(log ?? "").font(.footnote.monospaced()).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding() }
                        .navigationTitle("Log").navigationBarTitleDisplayMode(.inline)
                        .toolbar { Button("Done") { log = nil } }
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
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        GeometryReader { g in
            let w = min(g.size.width - 32, 364), s = size(w)
            ScriptWidgetView(out: preview.out, inWidget: false)
                .frame(width: s.width, height: s.height)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .shadow(color: .black.opacity(0.15), radius: 16, y: 6)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color(uiColor: .secondarySystemBackground))
        .overlay(alignment: .topTrailing) { Button("Done") { dismiss() }.padding() }
        .presentationDetents([.large])
    }
    private func size(_ w: CGFloat) -> CGSize {
        switch preview.family { case "small": return CGSize(width: w * 0.467, height: w * 0.467); case "medium": return CGSize(width: w, height: w * 0.467)
        case "extraLarge": return CGSize(width: w, height: w * 1.63); default: return CGSize(width: w, height: w * 1.05) }
    }
}

/// Plain code editor. Smart quotes and autocorrect are off, because they break code.
struct CodeView: UIViewRepresentable {
    @Binding var text: String
    func makeUIView(context: Context) -> UITextView {
        let v = UITextView()
        v.font = .monospacedSystemFont(ofSize: 14, weight: .regular)
        v.autocorrectionType = .no; v.autocapitalizationType = .none; v.spellCheckingType = .no
        v.smartQuotesType = .no; v.smartDashesType = .no; v.smartInsertDeleteType = .no
        v.alwaysBounceVertical = true; v.keyboardDismissMode = .interactive
        v.textContainerInset = UIEdgeInsets(top: 12, left: 10, bottom: 40, right: 10)
        v.isFindInteractionEnabled = true
        v.delegate = context.coordinator
        return v
    }
    func updateUIView(_ v: UITextView, context: Context) { context.coordinator.parent = self; if v.text != text { v.text = text } }
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: CodeView
        init(_ p: CodeView) { parent = p }
        func textViewDidChange(_ v: UITextView) { parent.text = v.text }
    }
}
