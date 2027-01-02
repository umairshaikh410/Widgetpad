import AppIntents
import SwiftUI
import WidgetKit

struct ScriptEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Script"
    static var defaultQuery = ScriptQuery()
    let id: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(id)") }
}
struct ScriptQuery: EntityQuery {
    func entities(for ids: [String]) async throws -> [ScriptEntity] { ids.map { ScriptEntity(id: $0) } }
    func suggestedEntities() async throws -> [ScriptEntity] { Store.scripts().map { ScriptEntity(id: $0) } }
}
struct ChooseScript: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Choose Script"
    static var description = IntentDescription("Runs one of your scripts and shows its widget.")
    @Parameter(title: "Script") var script: ScriptEntity?
    @Parameter(title: "Parameter") var parameter: String?
}

struct Entry: TimelineEntry { let date: Date; let out: Output; var slots = AppSlots() }

func label(_ f: WidgetFamily) -> String {
    switch f { case .systemSmall: return "small"; case .systemMedium: return "medium"; case .systemLarge: return "large"; default: return "extraLarge" }
}
func runScript(_ name: String?, _ family: WidgetFamily, _ param: String?, _ from: String) async -> Output {
    Trace.add("\(from): script \(name ?? "none"), \(label(family))")
    guard let name else { return Output() }
    guard let source = Store.read(name) else {
        Trace.add("\(from): script file not found")
        return Output(error: Store.group == nil ? "This certificate has no App Group, so the widget can't read your scripts." : "The script “\(name)” was not found.")
    }
    let out = await ScriptRunner(inWidget: true).run(name: name, source: source, family: label(family), param: param)
    Trace.add("\(from): \(out.error ?? "finished"), \(out.images.count) images")
    Store.saveWidgetLog(name, "\(Date.now.formatted())  size: \(label(family))\n\(out.error == nil ? "Finished" : "Failed")\n\(out.log)")
    return out
}
func makeTimeline(_ out: Output) -> Timeline<Entry> {
    let soonest = Date.now.addingTimeInterval(out.error == nil ? 300 : 900)
    let asked = out.root?.refresh.map { Date(timeIntervalSince1970: $0 / 1000) } ?? Date.now.addingTimeInterval(1800)
    return Timeline(entries: [Entry(date: .now, out: out)], policy: .after(max(soonest, asked)))
}
var families: [WidgetFamily] {
    var f: [WidgetFamily] = [.systemSmall, .systemMedium, .systemLarge]
    #if IOS27SDK
    if #available(iOS 27.0, *) { f.append(.systemExtraLargePortrait) }
    #endif
    return f
}

struct Provider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> Entry { Trace.add("picker: placeholder"); return Entry(date: .now, out: Output()) }
    func snapshot(for c: ChooseScript, in context: Context) async -> Entry { Entry(date: .now, out: await runScript(c.script?.id, context.family, c.parameter, "picker snapshot")) }
    func timeline(for c: ChooseScript, in context: Context) async -> Timeline<Entry> { makeTimeline(await runScript(c.script?.id, context.family, c.parameter, "picker timeline")) }
}

struct SlotProvider: TimelineProvider {
    let slot: String
    private var hint: Output { var o = Output(); o.hint = "In WidgetPad, touch and hold a script and choose Use in Widget \(slot)."; return o }
    private func load(_ f: WidgetFamily, _ from: String) async -> Output {
        guard let n = Slots.read()[slot] else { Trace.add("\(from) \(slot): nothing chosen"); return hint }
        return await runScript(n, f, nil, "\(from) \(slot)")
    }
    func placeholder(in context: Context) -> Entry { Trace.add("slot \(slot): placeholder"); return Entry(date: .now, out: hint) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        let f = context.family
        Task { completion(Entry(date: .now, out: await load(f, "slot snapshot"))) }
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let f = context.family
        Task { completion(makeTimeline(await load(f, "slot timeline"))) }
    }
}
private func slotConfig(_ slot: String) -> some WidgetConfiguration {
    // Plain strings: WidgetKit stops the process if a name or description is an interpolated localized key.
    let name: String = "Widget " + slot, about: String = "Shows the script you chose for Widget " + slot + " in the app."
    return StaticConfiguration(kind: "Slot\(slot)", provider: SlotProvider(slot: slot)) { ScriptWidgetView(out: $0.out) }
        .configurationDisplayName(name).description(about)
        .supportedFamilies(families).contentMarginsDisabled()
}
struct SlotA: Widget { var body: some WidgetConfiguration { slotConfig("A") } }
struct SlotB: Widget { var body: some WidgetConfiguration { slotConfig("B") } }
struct SlotC: Widget { var body: some WidgetConfiguration { slotConfig("C") } }
struct SlotD: Widget { var body: some WidgetConfiguration { slotConfig("D") } }

struct ScriptWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "ScriptWidget", intent: ChooseScript.self, provider: Provider()) { ScriptWidgetView(out: $0.out) }
            .configurationDisplayName("Script Picker")
            .description("Choose a script with Edit Widget.")
            .supportedFamilies(families)
            .contentMarginsDisabled()
    }
}

#if IOS27SDK
/// A script plus eight slots, each holding any app or shortcut. Needs the app's identifier to match the certificate.
@available(iOS 27.0, *)
struct ChooseApps: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Choose Script and Apps"
    static var description = IntentDescription("Runs one of your scripts. Areas marked with appSlot open the apps you choose here.")
    @Parameter(title: "Script") var script: ScriptEntity?
    @Parameter(title: "App 1") var app1: SystemShortcut?
    @Parameter(title: "App 2") var app2: SystemShortcut?
    @Parameter(title: "App 3") var app3: SystemShortcut?
    @Parameter(title: "App 4") var app4: SystemShortcut?
    @Parameter(title: "App 5") var app5: SystemShortcut?
    @Parameter(title: "App 6") var app6: SystemShortcut?
    @Parameter(title: "App 7") var app7: SystemShortcut?
    @Parameter(title: "App 8") var app8: SystemShortcut?
    var slots: AppSlots {
        var s = AppSlots()
        for (i, a) in [app1, app2, app3, app4, app5, app6, app7, app8].enumerated() { if let a { s.chosen[i + 1] = a } }
        return s
    }
}
@available(iOS 27.0, *)
struct AppsProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> Entry { Trace.add("apps: placeholder"); return Entry(date: .now, out: Output()) }
    private func load(_ c: ChooseApps, _ f: WidgetFamily, _ from: String) async -> Timeline<Entry> {
        let slots = c.slots
        Trace.add("\(from): slots \(slots.chosen.keys.sorted())")
        let t = makeTimeline(await runScript(c.script?.id, f, nil, from))
        return Timeline(entries: t.entries.map { Entry(date: $0.date, out: $0.out, slots: slots) }, policy: t.policy)
    }
    func snapshot(for c: ChooseApps, in context: Context) async -> Entry { await load(c, context.family, "apps snapshot").entries[0] }
    func timeline(for c: ChooseApps, in context: Context) async -> Timeline<Entry> { await load(c, context.family, "apps timeline") }
}
@available(iOS 27.0, *)
struct AppsWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "AppsWidget", intent: ChooseApps.self, provider: AppsProvider()) { e in ScriptWidgetView(out: e.out).environment(\.appSlots, e.slots) }
            .configurationDisplayName("Script and Apps")
            .description("Choose a script and the apps it opens with Edit Widget.")
            .supportedFamilies(families)
            .contentMarginsDisabled()
    }
}
#endif

@main struct WidgetPadWidgets: WidgetBundle {
    init() { Trace.start() }
    var body: some Widget {
        SlotA(); SlotB(); SlotC(); SlotD(); ScriptWidget()
        #if IOS27SDK
        if #available(iOS 27.0, *) { AppsWidget() }
        #endif
    }
}
