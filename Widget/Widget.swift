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

struct Entry: TimelineEntry { let date: Date; let out: Output }

struct Provider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: .now, out: Output()) }
    func snapshot(for c: ChooseScript, in context: Context) async -> Entry { Entry(date: .now, out: await run(c, context.family)) }
    func timeline(for c: ChooseScript, in context: Context) async -> Timeline<Entry> {
        let out = await run(c, context.family)
        let soonest = Date.now.addingTimeInterval(out.error == nil ? 300 : 900)
        let asked = out.root?.refresh.map { Date(timeIntervalSince1970: $0 / 1000) } ?? Date.now.addingTimeInterval(1800)
        return Timeline(entries: [Entry(date: .now, out: out)], policy: .after(max(soonest, asked)))
    }
    private func run(_ c: ChooseScript, _ family: WidgetFamily) async -> Output {
        guard let name = c.script?.id else { return Output() }
        guard let source = Store.read(name) else {
            return Output(error: Store.group == nil ? "This certificate has no App Group, so the widget can't read your scripts." : "The script “\(name)” was not found.")
        }
        let out = await ScriptRunner(inWidget: true).run(name: name, source: source, family: label(family), param: c.parameter)
        Store.saveWidgetLog(name, "\(Date.now.formatted())  size: \(label(family))\n\(out.error == nil ? "Finished" : "Failed")\n\(out.log)")
        return out
    }
    private func label(_ f: WidgetFamily) -> String {
        switch f { case .systemSmall: return "small"; case .systemMedium: return "medium"; case .systemLarge: return "large"; default: return "extraLarge" }
    }
}

struct ScriptWidget: Widget {
    private var families: [WidgetFamily] {
        var f: [WidgetFamily] = [.systemSmall, .systemMedium, .systemLarge]
        #if IOS27SDK
        if #available(iOS 27.0, *) { f.append(.systemExtraLargePortrait) }
        #endif
        return f
    }
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "ScriptWidget", intent: ChooseScript.self, provider: Provider()) { ScriptWidgetView(out: $0.out) }
            .configurationDisplayName("Run Script")
            .description("Shows the widget made by one of your scripts.")
            .supportedFamilies(families)
            .contentMarginsDisabled()
    }
}

@main struct WidgetPadWidgets: WidgetBundle { var body: some Widget { ScriptWidget() } }
