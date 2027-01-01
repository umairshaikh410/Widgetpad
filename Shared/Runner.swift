import CoreLocation
import EventKit
import JavaScriptCore
import UIKit

typealias Obj = [String: Any]

/// What only the app can do: show previews, alerts and links.
protocol ScriptHost: AnyObject {
    func present(_ out: Output, family: String, done: @escaping () -> Void)
    func alert(_ p: Obj, done: @escaping (Obj) -> Void)
    func open(_ url: URL)
}

final class ScriptRunner: NSObject, CLLocationManagerDelegate {
    private let queue = DispatchQueue(label: "widgetpad.js")
    private let lock = NSLock()
    private var ctx: JSContext?
    private var images: [String: UIImage] = [:]
    private var logText = ""
    private var finish: ((Output) -> Void)?
    private weak var host: ScriptHost?
    private let inWidget: Bool
    private var manager: CLLocationManager?
    private var locationDone: ((Result<Any, Error>) -> Void)?
    private let events = EKEventStore()

    struct Failure: LocalizedError { let text: String; init(_ t: String) { text = t }; var errorDescription: String? { text } }

    init(inWidget: Bool, host: ScriptHost? = nil) { self.inWidget = inWidget; self.host = host }

    func run(name: String, source: String, family: String, param: String?) async -> Output {
        await Health.fillStepFiles(for: source, inWidget: inWidget)
        return await withCheckedContinuation { (c: CheckedContinuation<Output, Never>) in
            finish = { c.resume(returning: $0) }
            queue.async { self.start(name, source, family, param) }
            if inWidget { DispatchQueue.global().asyncAfter(deadline: .now() + 20) { self.end("The script took longer than 20 seconds.") } }
        }
    }

    private func end(_ error: String?, root: Node? = nil) {
        lock.lock(); let f = finish; finish = nil; let text = logText; lock.unlock()
        guard let f else { return }
        f(Output(root: root, images: images, error: error, log: text + (error.map { "\n" + $0 } ?? "")))
    }

    private func start(_ name: String, _ source: String, _ family: String, _ param: String?) {
        guard let c = JSContext(), let url = Bundle.main.url(forResource: "prelude", withExtension: "js"),
              let prelude = try? String(contentsOf: url, encoding: .utf8) else { return end("The script engine could not start.") }
        ctx = c
        var failure: String?
        c.exceptionHandler = { _, e in
            let line = e?.objectForKeyedSubscript("line")?.toInt32() ?? 0
            failure = (e?.toString() ?? "Unknown error") + (line > 0 ? " (line \(line))" : "")
        }
        let log: @convention(block) (String) -> Void = { [weak self] s in self?.lock.lock(); self?.logText += s + "\n"; self?.lock.unlock() }
        let sync: @convention(block) (String, String) -> String = { [weak self] fn, p in self?.sync(fn, p) ?? "{}" }
        let async: @convention(block) (String, Int, String) -> Void = { [weak self] fn, id, p in self?.async(fn, id, p) }
        let done: @convention(block) (String) -> Void = { [weak self] e in self?.scriptEnded(e) }
        c.setObject(log, forKeyedSubscript: "__nLog" as NSString)
        c.setObject(sync, forKeyedSubscript: "__nSync" as NSString)
        c.setObject(async, forKeyedSubscript: "__nAsync" as NSString)
        c.setObject(done, forKeyedSubscript: "__nDone" as NSString)
        let boot: Obj = ["name": name, "inWidget": inWidget, "family": family, "param": param ?? ""]
        c.setObject(json(boot), forKeyedSubscript: "__boot" as NSString)
        c.evaluateScript(prelude)
        if let failure { return end(failure) }
        c.evaluateScript("globalThis.__main = async function () {" + source + "\n}", withSourceURL: URL(string: "script.js"))
        if let failure { return end(failure) }
        c.evaluateScript("__main().then(() => __nDone(''), (e) => __nDone(String(e) + (e && e.line ? ' (line ' + e.line + ')' : '')))")
        if let failure { end(failure) }
    }

    private func scriptEnded(_ error: String) {
        if !error.isEmpty { return end(error) }
        let text = ctx?.evaluateScript("__result()")?.toString() ?? ""
        if text.isEmpty { return end(inWidget ? "The script finished without calling Script.setWidget()." : nil) }
        do { end(nil, root: try JSONDecoder().decode(Node.self, from: Data(text.utf8))) } catch { end("Could not read the widget: \(error)") }
    }

    private func json(_ v: Any) -> String {
        guard let d = try? JSONSerialization.data(withJSONObject: v, options: [.fragmentsAllowed]) else { return "null" }
        return String(decoding: d, as: UTF8.self)
    }
    private func object(_ s: String) -> Obj { (try? JSONSerialization.jsonObject(with: Data(s.utf8))) as? Obj ?? [:] }
    private func decode<T: Decodable>(_ v: Any?) -> T? {
        guard let v, let d = try? JSONSerialization.data(withJSONObject: v, options: [.fragmentsAllowed]) else { return nil }
        return try? JSONDecoder().decode(T.self, from: d)
    }

    // MARK: Images

    private func keep(_ image: UIImage, max limit: CGFloat = 1200) -> Obj {
        var u = image
        let px = Swift.max(u.size.width, u.size.height) * u.scale
        if inWidget, px > limit, let small = u.preparingThumbnail(of: CGSize(width: u.size.width * u.scale * limit / px, height: u.size.height * u.scale * limit / px)) {
            u = small
        }
        let id = UUID().uuidString
        images[id] = u
        return ["id": id, "w": Double(image.size.width), "h": Double(image.size.height)]
    }
    private func picture(_ j: JImage?) -> UIImage? {
        guard let j else { return nil }
        if let sym = j.sym { return UIImage(systemName: sym, withConfiguration: UIImage.SymbolConfiguration(pointSize: j.s ?? 17, weight: symbolWeight(j.sw))) }
        return j.id.flatMap { images[$0] }
    }
    private func symbolWeight(_ w: String?) -> UIImage.SymbolWeight {
        switch w { case "ultraLight": return .ultraLight; case "thin": return .thin; case "light": return .light; case "medium": return .medium
        case "semibold": return .semibold; case "bold": return .bold; case "heavy": return .heavy; case "black": return .black; default: return .regular }
    }

    private func draw(_ p: Obj) -> Obj {
        let size = CGSize(width: Swift.max(1, p["w"] as? Double ?? 1), height: Swift.max(1, p["h"] as? Double ?? 1))
        let format = UIGraphicsImageRendererFormat()
        format.opaque = p["opaque"] as? Bool ?? false
        format.scale = (p["screen"] as? Bool ?? false) ? UIScreen.main.scale : 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { r in
            let g = r.cgContext
            var font = UIFont.systemFont(ofSize: 16), textColor = UIColor.black, align = NSTextAlignment.left
            func attrs() -> [NSAttributedString.Key: Any] {
                let s = NSMutableParagraphStyle(); s.alignment = align
                return [.font: font, .foregroundColor: textColor, .paragraphStyle: s]
            }
            for c in p["cmds"] as? [Obj] ?? [] {
                let n = (c["n"] as? [Double] ?? []).map { CGFloat($0) }
                let color = { (self.decode(c["c"]) as JColor?)?.ui ?? .black }
                func rect() -> CGRect { n.count >= 4 ? CGRect(x: n[0], y: n[1], width: n[2], height: n[3]) : .zero }
                switch c["op"] as? String {
                case "fc": g.setFillColor(color().cgColor)
                case "sc": g.setStrokeColor(color().cgColor)
                case "lw": g.setLineWidth(n.first ?? 1)
                case "fr": g.fill(rect())
                case "fe": g.fillEllipse(in: rect())
                case "sr": g.stroke(rect())
                case "se": g.strokeEllipse(in: rect())
                case "path": g.addPath(path(c["path"] as? [Obj] ?? []))
                case "fp": g.fillPath()
                case "sp": g.strokePath()
                case "font": font = (decode(c["f"]) as JFont?)?.ui ?? font
                case "tc": textColor = color()
                case "al": align = n.first == 1 ? .center : n.first == 2 ? .right : .left
                case "t": if n.count >= 2 { (c["t"] as? String ?? "").draw(at: CGPoint(x: n[0], y: n[1]), withAttributes: attrs()) }
                case "tr": (c["t"] as? String ?? "").draw(with: rect(), options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attrs(), context: nil)
                case "i": picture(decode(c["img"]) as JImage?)?.draw(in: rect())
                default: break
                }
            }
        }
        return keep(image)
    }
    private func path(_ ops: [Obj]) -> CGPath {
        let p = CGMutablePath()
        for o in ops {
            let n = (o["n"] as? [Double] ?? []).map { CGFloat($0) }
            switch (o["k"] as? String ?? "", n.count) {
            case ("m", 2): p.move(to: CGPoint(x: n[0], y: n[1]))
            case ("l", 2): p.addLine(to: CGPoint(x: n[0], y: n[1]))
            case ("q", 4): p.addQuadCurve(to: CGPoint(x: n[0], y: n[1]), control: CGPoint(x: n[2], y: n[3]))
            case ("c", 6): p.addCurve(to: CGPoint(x: n[0], y: n[1]), control1: CGPoint(x: n[2], y: n[3]), control2: CGPoint(x: n[4], y: n[5]))
            case ("r", 4): p.addRect(CGRect(x: n[0], y: n[1], width: n[2], height: n[3]))
            case ("e", 4): p.addEllipse(in: CGRect(x: n[0], y: n[1], width: n[2], height: n[3]))
            case ("rr", 6):
                let r = CGRect(x: n[0], y: n[1], width: n[2], height: n[3])
                p.addRoundedRect(in: r, cornerWidth: Swift.max(0, min(n[4], r.width / 2)), cornerHeight: Swift.max(0, min(n[5], r.height / 2)))
            case ("z", _): p.closeSubpath()
            default: break
            }
        }
        return p
    }

    // MARK: Commands that answer at once

    private func sync(_ fn: String, _ raw: String) -> String {
        let p = object(raw)
        do { return json(["value": try answer(fn, p) ?? NSNull()]) } catch { return json(["error": error.localizedDescription]) }
    }

    private func answer(_ fn: String, _ p: Obj) throws -> Any? {
        let fm = FileManager.default
        let path = p["path"] as? String ?? ""
        let url = URL(fileURLWithPath: path)
        switch fn {
        case "dir":
            switch p["k"] as? String { case "temp": return fm.temporaryDirectory.path; case "cache": return Store.dir("Cache").path
            case "library": return Store.dir("Library").path; default: return Store.dir("Documents").path }
        case "exists": return fm.fileExists(atPath: path)
        case "isDir": var d: ObjCBool = false; return fm.fileExists(atPath: path, isDirectory: &d) && d.boolValue
        case "mkdir": try fm.createDirectory(at: url, withIntermediateDirectories: true); return nil
        case "remove": try fm.removeItem(at: url); return nil
        case "list": return try fm.contentsOfDirectory(atPath: path)
        case "move": try fm.moveItem(atPath: path, toPath: p["to"] as? String ?? ""); return nil
        case "copy": try fm.copyItem(atPath: path, toPath: p["to"] as? String ?? ""); return nil
        case "readString": return try String(contentsOf: url, encoding: .utf8)
        case "writeString": try (p["s"] as? String ?? "").write(to: url, atomically: true, encoding: .utf8); return nil
        case "readB64": return try Data(contentsOf: url).base64EncodedString()
        case "writeB64": try (Data(base64Encoded: p["b64"] as? String ?? "") ?? Data()).write(to: url); return nil
        case "mtime": return ((try? fm.attributesOfItem(atPath: path))?[.modificationDate] as? Date).map { $0.timeIntervalSince1970 * 1000 }
        case "fsize": return (((try? fm.attributesOfItem(atPath: path))?[.size] as? Int) ?? 0) / 1000
        case "toB64": return Data((p["s"] as? String ?? "").utf8).base64EncodedString()
        case "fromB64": return Data(base64Encoded: p["b64"] as? String ?? "").map { String(decoding: $0, as: UTF8.self) }
        case "imageFile": return UIImage(contentsOfFile: path).map { keep($0) }
        case "imageData": return Data(base64Encoded: p["b64"] as? String ?? "").flatMap { UIImage(data: $0) }.map { keep($0) }
        case "png":
            guard let d = picture(decode(p["img"]) as JImage?)?.pngData() else { throw Failure("Could not save that image") }
            return d.base64EncodedString()
        case "symbolExists": return UIImage(systemName: p["name"] as? String ?? "") != nil
        case "draw": return draw(p)
        case "uuid": return UUID().uuidString
        case "copyText": UIPasteboard.general.string = p["s"] as? String; return nil
        case "device":
            let d = UIDevice.current, s = UIScreen.main
            d.isBatteryMonitoringEnabled = true
            return ["w": Double(min(s.bounds.width, s.bounds.height)), "h": Double(max(s.bounds.width, s.bounds.height)), "scale": Double(s.scale),
                    "dark": s.traitCollection.userInterfaceStyle == .dark, "locale": Locale.current.identifier,
                    "language": Locale.preferredLanguages.first ?? "en", "model": d.model, "name": d.name, "version": d.systemVersion,
                    "battery": Double(d.batteryLevel), "charging": d.batteryState == .charging] as Obj
        case "dateString": return formatter(p).string(from: date(p["t"]))
        case "dateParse": return formatter(p).date(from: p["s"] as? String ?? "").map { $0.timeIntervalSince1970 * 1000 }
        case "relative": return RelativeDateTimeFormatter().localizedString(for: date(p["t"]), relativeTo: date(p["r"]))
        default: throw Failure("Unknown command \(fn)")
        }
    }
    private func date(_ v: Any?) -> Date { Date(timeIntervalSince1970: (v as? Double ?? 0) / 1000) }
    private func formatter(_ p: Obj) -> DateFormatter {
        let f = DateFormatter()
        if let l = p["loc"] as? String { f.locale = Locale(identifier: l) }
        if let s = p["f"] as? String { f.dateFormat = s } else {
            f.dateStyle = DateFormatter.Style(rawValue: UInt(p["ds"] as? Int ?? 0)) ?? .none
            f.timeStyle = DateFormatter.Style(rawValue: UInt(p["ts"] as? Int ?? 0)) ?? .none
        }
        return f
    }

    // MARK: Commands that take time

    private func async(_ fn: String, _ id: Int, _ raw: String) {
        let p = object(raw)
        let reply: (Result<Any, Error>) -> Void = { [weak self] r in
            self?.queue.async {
                guard let self, let c = self.ctx else { return }
                let settle = c.objectForKeyedSubscript("__settle")
                switch r {
                case .success(let v): settle?.call(withArguments: [id, true, v is Void ? "" : self.json(v)])
                case .failure(let e): settle?.call(withArguments: [id, false, e.localizedDescription])
                }
            }
        }
        switch fn {
        case "sleep": queue.asyncAfter(deadline: .now() + (p["ms"] as? Double ?? 0) / 1000) { reply(.success(())) }
        case "http": http(p, reply)
        case "location": DispatchQueue.main.async { self.locate(reply) }
        case "geocode":
            CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: p["lat"] as? Double ?? 0, longitude: p["lon"] as? Double ?? 0)) { marks, e in
                if let e { return reply(.failure(e)) }
                reply(.success((marks ?? []).map { m -> Obj in ["name": m.name ?? "", "locality": m.locality ?? "", "subLocality": m.subLocality ?? "", "administrativeArea": m.administrativeArea ?? "", "country": m.country ?? "", "isoCountryCode": m.isoCountryCode ?? "", "postalCode": m.postalCode ?? ""] }))
            }
        case "events", "calendars": calendar(fn, p, reply)
        case "reminders": reminders(reply)
        case "health":
            Task {
                do {
                    let t = try await Health.totals(p["kind"] as? String ?? "steps", days: p["days"] as? Int ?? 1, inWidget: self.inWidget)
                    reply(.success(t.map { ["date": $0.0.timeIntervalSince1970 * 1000, "value": $0.1] as Obj }))
                } catch { reply(.failure(error)) }
            }
        case "present":
            guard let host else { return reply(.success(())) }
            let node: Node? = decode(p["widget"])
            let out = Output(root: node, images: images, error: node == nil ? "Could not read the widget" : nil)
            DispatchQueue.main.async { host.present(out, family: p["family"] as? String ?? "large") { reply(.success(())) } }
        case "alert":
            guard let host else { return reply(.failure(Failure("Alerts can't be shown in a widget"))) }
            DispatchQueue.main.async { host.alert(p) { reply(.success($0)) } }
        case "open":
            if let u = URL(string: p["url"] as? String ?? "") { DispatchQueue.main.async { self.host?.open(u) } }
            reply(.success(()))
        default: reply(.failure(Failure("Unknown command \(fn)")))
        }
    }

    private func http(_ p: Obj, _ reply: @escaping (Result<Any, Error>) -> Void) {
        let text = p["url"] as? String ?? ""
        guard let url = URL(string: text) else { return reply(.failure(Failure("Invalid URL: \(text)"))) }
        var r = URLRequest(url: url, timeoutInterval: min(p["timeout"] as? Double ?? 60, inWidget ? 12 : 60))
        r.httpMethod = p["method"] as? String ?? "GET"
        for (k, v) in p["headers"] as? Obj ?? [:] { r.setValue("\(v)", forHTTPHeaderField: k) }
        if let b = p["body"] as? String { r.httpBody = Data(b.utf8) }
        URLSession.shared.dataTask(with: r) { [weak self] data, response, e in
            if let e { return reply(.failure(e)) }
            guard let self else { return }
            self.queue.async {
                let h = response as? HTTPURLResponse
                var headers: Obj = [:]
                h?.allHeaderFields.forEach { headers["\($0.key)"] = "\($0.value)" }
                var o: Obj = ["status": h?.statusCode ?? 0, "headers": headers, "mime": response?.mimeType ?? "", "url": response?.url?.absoluteString ?? ""]
                let d = data ?? Data()
                switch p["as"] as? String {
                case "image": if let u = UIImage(data: d) { o["img"] = self.keep(u) }
                case "data": o["b64"] = d.base64EncodedString()
                default: o["text"] = String(decoding: d, as: UTF8.self)
                }
                reply(.success(o))
            }
        }.resume()
    }

    private func locate(_ reply: @escaping (Result<Any, Error>) -> Void) {
        locationDone?(.failure(Failure("Replaced by a newer location request")))
        locationDone = reply
        let m = CLLocationManager()
        manager = m
        m.desiredAccuracy = kCLLocationAccuracyKilometer
        m.delegate = self
        DispatchQueue.main.asyncAfter(deadline: .now() + (inWidget ? 6 : 30)) { [weak self] in
            guard self?.manager === m else { return }
            self?.located(.failure(Failure("Location timed out")))
        }
    }
    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        guard locationDone != nil else { return }
        switch m.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            if let l = m.location, -l.timestamp.timeIntervalSinceNow < 1800 { deliver(l) } else { m.requestLocation() }
        case .notDetermined:
            if inWidget { located(.failure(Failure("Run the script in the app once and allow location"))) } else { m.requestWhenInUseAuthorization() }
        default: located(.failure(Failure("Location access is turned off for this app")))
        }
    }
    func locationManager(_ m: CLLocationManager, didUpdateLocations l: [CLLocation]) { if let x = l.last { deliver(x) } }
    func locationManager(_ m: CLLocationManager, didFailWithError e: Error) { located(.failure(e)) }
    private func deliver(_ l: CLLocation) {
        located(.success(["latitude": l.coordinate.latitude, "longitude": l.coordinate.longitude, "altitude": l.altitude,
                          "horizontalAccuracy": l.horizontalAccuracy, "verticalAccuracy": l.verticalAccuracy] as Obj))
    }
    private func located(_ r: Result<Any, Error>) { let d = locationDone; locationDone = nil; manager = nil; d?(r) }

    private func allow(_ type: EKEntityType, _ reply: @escaping (Result<Any, Error>) -> Void, then: @escaping () -> Void) {
        let status = EKEventStore.authorizationStatus(for: type)
        if status == .fullAccess { return then() }
        let what = type == .event ? "calendar" : "reminders"
        if inWidget || status != .notDetermined { return reply(.failure(Failure("This app has no \(what) access. Run the script in the app and allow it."))) }
        let done: (Bool, Error?) -> Void = { ok, e in ok ? then() : reply(.failure(e ?? Failure("The \(what) request was declined"))) }
        if type == .event { events.requestFullAccessToEvents(completion: done) } else { events.requestFullAccessToReminders(completion: done) }
    }
    private func hex(_ c: CGColor?) -> String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(cgColor: c ?? UIColor.systemBlue.cgColor).getRed(&r, green: &g, blue: &b, alpha: &a)
        let i = { (v: CGFloat) in Int(Swift.max(0, min(1, v)) * 255) }
        return String(format: "%02X%02X%02X", i(r), i(g), i(b))
    }
    private func calendar(_ fn: String, _ p: Obj, _ reply: @escaping (Result<Any, Error>) -> Void) {
        allow(.event, reply) {
            let all = self.events.calendars(for: .event)
            if fn == "calendars" { return reply(.success(all.map { ["title": $0.title, "id": $0.calendarIdentifier, "color": self.hex($0.cgColor)] as Obj })) }
            let ids = p["cals"] as? [String]
            let q = self.events.predicateForEvents(withStart: self.date(p["from"]), end: self.date(p["to"]), calendars: ids.map { i in all.filter { i.contains($0.calendarIdentifier) } })
            let list = self.events.events(matching: q).sorted { $0.startDate < $1.startDate }
            reply(.success(list.map { e -> Obj in
                ["identifier": e.eventIdentifier ?? "", "title": e.title ?? "", "location": e.location ?? "", "notes": e.notes ?? "", "isAllDay": e.isAllDay,
                 "start": e.startDate.timeIntervalSince1970 * 1000, "end": e.endDate.timeIntervalSince1970 * 1000,
                 "cal": e.calendar?.title ?? "", "calId": e.calendar?.calendarIdentifier ?? "", "color": self.hex(e.calendar?.cgColor)]
            }))
        }
    }
    private func reminders(_ reply: @escaping (Result<Any, Error>) -> Void) {
        allow(.reminder, reply) {
            let q = self.events.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)
            self.events.fetchReminders(matching: q) { list in
                reply(.success((list ?? []).map { r -> Obj in
                    var o: Obj = ["identifier": r.calendarItemIdentifier, "title": r.title ?? "", "notes": r.notes ?? "", "priority": r.priority, "cal": r.calendar?.title ?? "", "color": self.hex(r.calendar?.cgColor)]
                    if let c = r.dueDateComponents, let d = Foundation.Calendar.current.date(from: c) { o["due"] = d.timeIntervalSince1970 * 1000 }
                    return o
                }))
            }
        }
    }
}
