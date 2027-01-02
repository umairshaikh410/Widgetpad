import SwiftUI

/// Draws a script's widget. `inWidget` is false for the preview inside the app.
struct ScriptWidgetView: View {
    let out: Output
    var inWidget = true
    private var method: TapMethod { Links.method }
    var body: some View {
        if let root = out.root, out.error == nil {
            let p = root.pad ?? [16, 16, 16, 16]
            let content = VStack(alignment: .leading, spacing: root.spacing ?? 0) {
                ForEach(Array((root.kids ?? []).enumerated()), id: \.offset) { NodeView(node: $0.element, images: out.images, vertical: true) }
            }
            .padding(EdgeInsets(top: p[0], leading: p[1], bottom: p[2], trailing: p[3]))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            if inWidget {
                content.containerBackground(for: .widget) { Backdrop(node: root, images: out.images, fallback: true) }
                    .background { if let u = root.url.flatMap({ URL(string: $0) }), method != .app { TapArea(url: u) { Color.clear } } }
                    .widgetURL(root.url.flatMap { URL(string: $0) }.map(Links.wrap))
                    .environment(\.tapMethod, method)
            } else {
                content.background { Backdrop(node: root, images: out.images, fallback: true) }
            }
        } else {
            let box = VStack(alignment: .leading, spacing: 6) {
                Image(systemName: out.error == nil ? "curlybraces" : "exclamationmark.triangle").font(.title2)
                Text(out.error == nil ? "Choose a script" : "Script error").font(.headline)
                Text(out.error ?? out.hint ?? "Touch and hold this widget, then tap Edit Widget.").font(.caption).foregroundStyle(.secondary)
            }.padding(16).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            if inWidget { box.containerBackground(for: .widget) { Color(uiColor: .systemBackground) } }
            else { box.background(Color(uiColor: .systemBackground)) }
        }
    }
}

struct Backdrop: View {
    let node: Node; let images: [String: UIImage]; var fallback = false
    var body: some View {
        ZStack {
            if let c = node.bg { c.color } else if fallback { Color(uiColor: .systemBackground) }
            if let g = node.grad {
                LinearGradient(stops: g.c.enumerated().map { i, c in
                    Gradient.Stop(color: c.color, location: i < g.l.count ? g.l[i] : Double(i) / Double(max(1, g.c.count - 1)))
                }, startPoint: UnitPoint(x: g.s[0], y: g.s[1]), endPoint: UnitPoint(x: g.e[0], y: g.e[1]))
            }
            if let id = node.bgImg?.id, let u = images[id] {
                GeometryReader { g in Image(uiImage: u).resizable().scaledToFill().frame(width: g.size.width, height: g.size.height).clipped() }
            }
        }
    }
}

struct NodeView: View {
    let node: Node; let images: [String: UIImage]; let vertical: Bool

    var body: some View {
        if node.k == "spacer" {
            if let l = node.len { Color.clear.frame(width: vertical ? 0 : l, height: vertical ? l : 0) } else { Spacer(minLength: 0) }
        } else if let n = node.slot {
            SlotArea(slot: n, url: node.url.flatMap { URL(string: $0) }, forced: node.tap.flatMap { TapMethod(rawValue: $0) }) { effects }
        } else if let s = node.url, let u = URL(string: s) {
            TapArea(url: u, forced: node.tap.flatMap { TapMethod(rawValue: $0) }) { effects }
        } else { effects }
    }

    @ViewBuilder private var effects: some View {
        if let s = node.sh { core.shadow(color: s.c.color, radius: s.r, x: s.x, y: s.y).opacity(node.op ?? 1) }
        else { core.opacity(node.op ?? 1) }
    }
    @ViewBuilder private var core: some View {
        switch node.k { case "stack": stack; case "image": aligned(AnyView(image)); default: aligned(AnyView(text)) }
    }

    /// Alignment only stretches an item across the widget when the script asked for it, and only in vertical layouts.
    @ViewBuilder private func aligned(_ v: AnyView) -> some View {
        if vertical, let a = node.al { v.frame(maxWidth: .infinity, alignment: a == 1 ? .center : a == 2 ? .trailing : .leading) } else { v }
    }

    private var text: some View {
        var t: Text
        if let d = node.date {
            let date = Date(timeIntervalSince1970: d / 1000)
            switch node.style { case "time": t = Text(date, style: .time); case "relative": t = Text(date, style: .relative)
            case "offset": t = Text(date, style: .offset); case "timer": t = Text(date, style: .timer); default: t = Text(date, style: .date) }
        } else { t = Text(verbatim: node.text ?? "") }
        t = t.font(node.font?.font ?? .system(size: 16))
        return t.foregroundStyle(node.color?.color ?? Color.primary)
            .lineLimit((node.lines ?? 0) > 0 ? node.lines : nil)
            .minimumScaleFactor(node.scale ?? 1)
            .multilineTextAlignment(node.al == 1 ? .center : node.al == 2 ? .trailing : .leading)
    }

    @ViewBuilder private var image: some View {
        if let j = node.img {
            let fill = node.mode == "fill"
            let shape = RoundedRectangle(cornerRadius: node.corner ?? 0, style: .continuous)
            Group {
                if let sym = j.sym {
                    let base = Image(systemName: sym).renderingMode(.template)
                    if let z = node.size {
                        base.resizable().aspectRatio(contentMode: fill ? .fill : .fit).fontWeight(weight(j.sw)).frame(width: z[0], height: z[1])
                    } else { base.font(.system(size: j.s ?? 17, weight: weight(j.sw))) }
                } else if let id = j.id, let u = images[id] {
                    let base = Image(uiImage: u).renderingMode(node.tint == nil ? .original : .template)
                    if let z = node.size { base.resizable().aspectRatio(contentMode: fill ? .fill : .fit).frame(width: z[0], height: z[1]) }
                    else if node.resizable == false { base }
                    else { base.resizable().aspectRatio(contentMode: fill ? .fill : .fit).frame(maxWidth: j.w, maxHeight: j.h) }
                }
            }
            .foregroundStyle(node.tint?.color ?? Color.primary)
            .clipShape(shape)
            .overlay { if let b = node.border { shape.strokeBorder(b.c.color, lineWidth: b.w) } }
        }
    }
    private func weight(_ w: String?) -> Font.Weight {
        switch w { case "ultraLight": return .ultraLight; case "thin": return .thin; case "light": return .light; case "medium": return .medium
        case "semibold": return .semibold; case "bold": return .bold; case "heavy": return .heavy; case "black": return .black; default: return .regular }
    }

    private var stack: some View {
        let v = node.v ?? false, a = node.a ?? 0
        let p = node.pad ?? [0, 0, 0, 0]
        let w: CGFloat? = node.size.flatMap { $0[0] > 0 ? CGFloat($0[0]) : nil }
        let h: CGFloat? = node.size.flatMap { $0[1] > 0 ? CGFloat($0[1]) : nil }
        let shape = RoundedRectangle(cornerRadius: node.corner ?? 0, style: .continuous)
        let kids = Array((node.kids ?? []).enumerated())
        let align: Alignment = a == 1 ? .center : v ? (a == 2 ? .topTrailing : .topLeading) : (a == 2 ? .bottomLeading : .topLeading)
        return Group {
            if v { VStack(alignment: a == 1 ? .center : a == 2 ? .trailing : .leading, spacing: node.spacing ?? 0) { ForEach(kids, id: \.offset) { NodeView(node: $0.element, images: images, vertical: true) } } }
            else { HStack(alignment: a == 1 ? .center : a == 2 ? .bottom : .top, spacing: node.spacing ?? 0) { ForEach(kids, id: \.offset) { NodeView(node: $0.element, images: images, vertical: false) } } }
        }
        .padding(EdgeInsets(top: p[0], leading: p[1], bottom: p[2], trailing: p[3]))
        .frame(width: w, height: h, alignment: align)
        .background { Backdrop(node: node, images: images) }
        .clipShape(shape.size(wide: node.corner == nil))
        .overlay { if let b = node.border { shape.strokeBorder(b.c.color, lineWidth: b.w) } }
    }
}

/// Stacks without a corner radius must not cut off content that sticks out, so their clip area is made very large.
struct StackClip: Shape { var inner: RoundedRectangle; var wide: Bool
    func path(in r: CGRect) -> Path { wide ? Path(r.insetBy(dx: -2000, dy: -2000)) : inner.path(in: r) } }
extension RoundedRectangle { func size(wide: Bool) -> StackClip { StackClip(inner: self, wide: wide) } }
