// WidgetPad runtime: script commands written in JavaScript. Native work goes through the __n functions.
(function (g) {
  const pending = new Map(); let seq = 0;
  const call = (fn, payload) => new Promise((ok, no) => { const id = ++seq; pending.set(id, [ok, no]); g.__nAsync(fn, id, JSON.stringify(payload || {})); });
  g.__settle = (id, ok, json) => { const p = pending.get(id); if (!p) return; pending.delete(id); ok ? p[0](json === "" ? undefined : JSON.parse(json)) : p[1](new Error(json)); };
  const sync = (fn, payload) => { const r = JSON.parse(g.__nSync(fn, JSON.stringify(payload || {}))); if (r.error) throw new Error(r.error); return r.value; };

  const show = (v) => { if (typeof v === "string") return v; if (v instanceof Error) return String(v); try { const s = JSON.stringify(v); return s === undefined ? String(v) : s; } catch (e) { return String(v); } };
  const log = (k) => (...a) => { g.__nLog(k + a.map(show).join(" ")); };
  g.console = { log: log(""), warn: log("Warning: "), error: log("Error: "), logError: log("Error: ") };
  g.log = g.console.log; g.logWarning = g.console.warn; g.logError = g.console.error;

  class Point { constructor(x, y) { this.x = x; this.y = y; } }
  class Size { constructor(w, h) { this.width = w; this.height = h; } }
  class Rect { constructor(x, y, w, h) { this.x = x; this.y = y; this.width = w; this.height = h; }
    get minX() { return this.x; } get minY() { return this.y; } get maxX() { return this.x + this.width; } get maxY() { return this.y + this.height; }
    get midX() { return this.x + this.width / 2; } get midY() { return this.y + this.height / 2; }
    get origin() { return new Point(this.x, this.y); } get size() { return new Size(this.width, this.height); } }

  class Color {
    constructor(hex, alpha = 1) { let h = String(hex).replace("#", ""); if (h.length === 3) h = h.split("").map((c) => c + c).join("");
      if (!/^[0-9a-f]{6}([0-9a-f]{2})?$/i.test(h)) throw new Error("Invalid color: " + hex);
      if (h.length === 8) { alpha = parseInt(h.slice(6), 16) / 255; h = h.slice(0, 6); } this.hex = h; this.alpha = alpha; }
    get red() { return parseInt(this.hex.slice(0, 2), 16) / 255; } get green() { return parseInt(this.hex.slice(2, 4), 16) / 255; } get blue() { return parseInt(this.hex.slice(4, 6), 16) / 255; }
    static dynamic(l, d) { const c = new Color(l.hex, l.alpha); c.dark = d; return c; }
    _j() { const o = { h: this.hex, a: this.alpha }; if (this.dark) { o.dh = this.dark.hex; o.da = this.dark.alpha; } return o; }
  }
  Object.entries({ black: "000000", white: "FFFFFF", red: "FF3B30", green: "34C759", blue: "007AFF", yellow: "FFCC00", orange: "FF9500", purple: "AF52DE", cyan: "32ADE6", magenta: "FF00FF", brown: "A2845E", gray: "8E8E93", darkGray: "555555", lightGray: "AAAAAA" })
    .forEach(([k, v]) => { Color[k] = () => new Color(v); });
  Color.clear = () => new Color("000000", 0);

  class Font { constructor(name, size) { this.name = name; this.size = size; } _j() { return { n: this.name, s: this.size, w: this.weight, d: this.design, i: !!this.italic }; } }
  const mk = (size, weight, design, italic) => { const f = new Font(null, size); f.weight = weight; f.design = design; f.italic = italic; return f; };
  const W = { ultraLight: "ultraLight", thin: "thin", light: "light", regular: "regular", medium: "medium", semibold: "semibold", bold: "bold", heavy: "heavy", black: "black" };
  for (const k in W) { Font[k + "SystemFont"] = (s) => mk(s, k); Font[k + "MonospacedSystemFont"] = (s) => mk(s, k, "monospaced"); Font[k + "RoundedSystemFont"] = (s) => mk(s, k, "rounded"); }
  Font.systemFont = (s) => mk(s, "regular"); Font.italicSystemFont = (s) => mk(s, "regular", null, true);
  Object.entries({ largeTitle: 34, title1: 28, title2: 22, title3: 20, body: 17, callout: 16, subheadline: 15, footnote: 13, caption1: 12, caption2: 11 }).forEach(([k, s]) => { Font[k] = () => mk(s, "regular"); });
  Font.headline = () => mk(17, "semibold");

  class Image { constructor(d) { this._d = d; }
    get size() { return new Size(this._d.w, this._d.h); }
    static fromFile(path) { const d = sync("imageFile", { path }); return d ? new Image(d) : null; }
    static fromData(data) { const d = sync("imageData", { b64: data._b }); return d ? new Image(d) : null; } }
  class SFSymbol { constructor(name) { this._n = name; this._s = 24; this._w = "regular"; }
    static named(name) { return sync("symbolExists", { name }) ? new SFSymbol(name) : null; }
    applyFont(f) { this._s = f.size; if (f.weight) this._w = f.weight; }
    get image() { return new Image({ sym: this._n, s: this._s, sw: this._w, w: this._s, h: this._s }); } }
  for (const k in W) SFSymbol.prototype["apply" + k[0].toUpperCase() + k.slice(1) + "Weight"] = function () { this._w = k; };

  class Data { constructor(b) { this._b = b; }
    static fromString(s) { return new Data(sync("toB64", { s })); } static fromBase64String(s) { return new Data(s); }
    static fromFile(path) { return new Data(sync("readB64", { path })); }
    static fromPNG(img) { return new Data(sync("png", { img: img._d })); } static fromJPEG(img) { return new Data(sync("png", { img: img._d })); }
    toRawString() { return sync("fromB64", { b64: this._b }); } toBase64String() { return this._b; } }

  class Path { constructor() { this._o = []; }
    move(p) { this._o.push(["m", p.x, p.y]); } addLine(p) { this._o.push(["l", p.x, p.y]); }
    addQuadCurve(p, c) { this._o.push(["q", p.x, p.y, c.x, c.y]); } addCurve(p, a, b) { this._o.push(["c", p.x, p.y, a.x, a.y, b.x, b.y]); }
    addRect(r) { this._o.push(["r", r.x, r.y, r.width, r.height]); } addEllipse(r) { this._o.push(["e", r.x, r.y, r.width, r.height]); }
    addRoundedRect(r, cw, ch) { this._o.push(["rr", r.x, r.y, r.width, r.height, cw, ch]); }
    addLines(ps) { ps.forEach((p, i) => (i ? this.addLine(p) : this.move(p))); } addRects(rs) { rs.forEach((r) => this.addRect(r)); } closeSubpath() { this._o.push(["z"]); } }

  const RR = (r) => [r.x, r.y, r.width, r.height];
  class DrawContext { constructor() { this.size = new Size(200, 200); this.opaque = true; this.respectScreenScale = false; this._c = []; }
    _p(op, n, extra) { this._c.push(Object.assign({ op, n: n || [] }, extra)); }
    setFillColor(c) { this._p("fc", [], { c: c._j() }); } setStrokeColor(c) { this._p("sc", [], { c: c._j() }); } setLineWidth(w) { this._p("lw", [w]); }
    fill(r) { this.fillRect(r); } fillRect(r) { this._p("fr", RR(r)); } fillEllipse(r) { this._p("fe", RR(r)); } stroke(r) { this.strokeRect(r); } strokeRect(r) { this._p("sr", RR(r)); } strokeEllipse(r) { this._p("se", RR(r)); }
    addPath(p) { this._p("path", [], { path: p._o.map((o) => ({ k: o[0], n: o.slice(1) })) }); } fillPath() { this._p("fp"); } strokePath() { this._p("sp"); }
    setFont(f) { this._p("font", [], { f: f._j() }); } setTextColor(c) { this._p("tc", [], { c: c._j() }); }
    setTextAlignedLeft() { this._p("al", [0]); } setTextAlignedCenter() { this._p("al", [1]); } setTextAlignedRight() { this._p("al", [2]); }
    drawText(t, p) { this._p("t", [p.x, p.y], { t: String(t) }); } drawTextInRect(t, r) { this._p("tr", RR(r), { t: String(t) }); }
    drawImageInRect(i, r) { this._p("i", RR(r), { img: i._d }); } drawImageAtPoint(i, p) { this._p("i", [p.x, p.y, i.size.width, i.size.height], { img: i._d }); }
    getImage() { return new Image(sync("draw", { w: this.size.width, h: this.size.height, opaque: this.opaque, screen: this.respectScreenScale, cmds: this._c })); } }

  class LinearGradient { constructor() { this.colors = []; this.locations = []; this.startPoint = new Point(0.5, 0); this.endPoint = new Point(0.5, 1); }
    _j() { return { c: this.colors.map((c) => c._j()), l: this.locations, s: [this.startPoint.x, this.startPoint.y], e: [this.endPoint.x, this.endPoint.y] }; } }

  const col = (c) => (c ? c._j() : undefined);
  class Item { _eff() { return { op: this.opacity === undefined ? undefined : this.opacity, url: this.url || undefined, tap: this.tapMethod || undefined, slot: this.appSlot || undefined,
      sh: this.shadowRadius ? { c: col(this.shadowColor || Color.black()), r: this.shadowRadius, x: this.shadowOffset ? this.shadowOffset.x : 0, y: this.shadowOffset ? this.shadowOffset.y : 0 } : undefined }; }
    leftAlignText() { this._al = 0; } centerAlignText() { this._al = 1; } rightAlignText() { this._al = 2; }
    leftAlignImage() { this._al = 0; } centerAlignImage() { this._al = 1; } rightAlignImage() { this._al = 2; } }
  class WidgetText extends Item { constructor(t) { super(); this.text = t; this.lineLimit = 0; this.minimumScaleFactor = 1; }
    _j() { return Object.assign({ k: "text", text: String(this.text), font: this.font && this.font._j(), color: col(this.textColor), lines: this.lineLimit, scale: this.minimumScaleFactor, al: this._al }, this._eff()); } }
  class WidgetDate extends WidgetText { constructor(d) { super(""); this.date = d; this._s = "date"; }
    applyTimeStyle() { this._s = "time"; } applyDateStyle() { this._s = "date"; } applyRelativeStyle() { this._s = "relative"; } applyOffsetStyle() { this._s = "offset"; } applyTimerStyle() { this._s = "timer"; }
    _j() { return Object.assign(super._j(), { date: this.date.getTime(), style: this._s }); } }
  class WidgetImage extends Item { constructor(i) { super(); this.image = i; this.resizable = true; this._m = "fit"; }
    applyFittingContentMode() { this._m = "fit"; } applyFillingContentMode() { this._m = "fill"; }
    _j() { return Object.assign({ k: "image", img: this.image && this.image._d, size: this.imageSize && [this.imageSize.width, this.imageSize.height], tint: col(this.tintColor), corner: this.cornerRadius, circle: !!this.containerRelativeShape, resizable: this.resizable, mode: this._m, al: this._al, border: this.borderWidth ? { c: col(this.borderColor || Color.black()), w: this.borderWidth } : undefined }, this._eff()); } }
  class WidgetSpacer { constructor(l) { this.length = l === undefined ? null : l; } _j() { return { k: "spacer", len: this.length === null ? undefined : this.length }; } }
  class WidgetStack extends Item { constructor() { super(); this._c = []; this._v = false; this._a = 0; this.spacing = 0; }
    addText(t) { const x = new WidgetText(t); this._c.push(x); return x; } addDate(d) { const x = new WidgetDate(d); this._c.push(x); return x; }
    addImage(i) { const x = new WidgetImage(i); this._c.push(x); return x; } addSpacer(l) { const x = new WidgetSpacer(l); this._c.push(x); return x; }
    addStack() { const x = new WidgetStack(); this._c.push(x); return x; }
    layoutVertically() { this._v = true; } layoutHorizontally() { this._v = false; }
    topAlignContent() { this._a = 0; } centerAlignContent() { this._a = 1; } bottomAlignContent() { this._a = 2; }
    setPadding(t, l, b, r) { this._pad = [t, l, b, r]; } useDefaultPadding() { this._pad = undefined; }
    _j() { return Object.assign({ k: "stack", v: this._v, a: this._a, spacing: this.spacing, pad: this._pad, size: this.size && [this.size.width, this.size.height], bg: col(this.backgroundColor), grad: this.backgroundGradient && this.backgroundGradient._j(), bgImg: this.backgroundImage && this.backgroundImage._d, corner: this.cornerRadius, border: this.borderWidth ? { c: col(this.borderColor || Color.black()), w: this.borderWidth } : undefined, kids: this._c.map((c) => c._j()) }, this._eff()); } }
  class ListWidget extends WidgetStack { constructor() { super(); this._v = true; }
    _root() { const j = this._j(); j.refresh = this.refreshAfterDate ? this.refreshAfterDate.getTime() : undefined; return j; } }
  const present = (family) => function () { return call("present", { family, widget: this._root() }); };
  Object.assign(ListWidget.prototype, { presentSmall: present("small"), presentMedium: present("medium"), presentLarge: present("large"), presentExtraLarge: present("extraLarge"), presentAccessoryCircular: present("small"), presentAccessoryRectangular: present("small"), presentAccessoryInline: present("small") });

  class FM { documentsDirectory() { return sync("dir", { k: "documents" }); } libraryDirectory() { return sync("dir", { k: "library" }); } cacheDirectory() { return sync("dir", { k: "cache" }); } temporaryDirectory() { return sync("dir", { k: "temp" }); }
    joinPath(a, b) { return String(a).replace(/\/+$/, "") + "/" + String(b).replace(/^\/+/, ""); }
    fileExists(path) { return sync("exists", { path }); } isDirectory(path) { return sync("isDir", { path }); }
    createDirectory(path, deep) { sync("mkdir", { path, deep: !!deep }); } remove(path) { sync("remove", { path }); } listContents(path) { return sync("list", { path }); }
    move(a, b) { sync("move", { path: a, to: b }); } copy(a, b) { sync("copy", { path: a, to: b }); }
    readString(path) { return sync("readString", { path }); } writeString(path, s) { sync("writeString", { path, s: String(s) }); }
    read(path) { return Data.fromFile(path); } write(path, data) { sync("writeB64", { path, b64: data._b }); }
    readImage(path) { return Image.fromFile(path); } writeImage(path, img) { sync("writeB64", { path, b64: Data.fromPNG(img)._b }); }
    modificationDate(path) { const t = sync("mtime", { path }); return t === null ? null : new Date(t); } creationDate(path) { return this.modificationDate(path); }
    fileSize(path) { return sync("fsize", { path }); }
    fileName(p, ext) { const n = p.split("/").pop(); return ext ? n : n.replace(/\.[^.]+$/, ""); } fileExtension(p) { const m = /\.([^./]+)$/.exec(p); return m ? m[1] : ""; }
    isFileDownloaded() { return true; } isFileStoredIniCloud() { return false; } async downloadFileFromiCloud() {} bookmarkExists() { return false; } }
  const fm = new FM(); const FileManager = { local: () => fm, iCloud: () => fm };

  class Request { constructor(url) { this.url = url; this.method = "GET"; this.headers = {}; this.timeoutInterval = 60; }
    async _load(as) { const r = await call("http", { url: String(this.url), method: this.method, headers: this.headers, body: this.body === undefined ? undefined : this.body instanceof Data ? this.body.toRawString() : String(this.body), timeout: this.timeoutInterval, as }); this.response = { statusCode: r.status, headers: r.headers, mimeType: r.mime, url: r.url }; return r; }
    async loadString() { return (await this._load("string")).text; } async loadJSON() { return JSON.parse((await this._load("string")).text); }
    async load() { return new Data((await this._load("data")).b64); } async loadImage() { const r = await this._load("image"); if (!r.img) throw new Error("The response was not an image"); return new Image(r.img); } }

  const ISO = (d) => (d instanceof Date ? d.getTime() : d);
  class DateFormatter { constructor() { this._d = 0; this._t = 0; this.locale = null; } _o() { return { f: this.dateFormat, loc: this.locale, ds: this._d, ts: this._t }; }
    string(d) { return sync("dateString", Object.assign(this._o(), { t: ISO(d) })); } date(s) { const t = sync("dateParse", Object.assign(this._o(), { s })); return t === null ? null : new Date(t); } }
  ["No", "Short", "Medium", "Long", "Full"].forEach((n, i) => { DateFormatter.prototype[`use${n}DateStyle`] = function () { this._d = i; }; DateFormatter.prototype[`use${n}TimeStyle`] = function () { this._t = i; }; });
  class RelativeDateTimeFormatter { useNamedDateTimeStyle() {} useNumericDateTimeStyle() {} string(d, ref) { return sync("relative", { t: ISO(d), r: ISO(ref) }); } }

  const ev = (e) => Object.assign({}, e, { startDate: new Date(e.start), endDate: new Date(e.end), calendar: { title: e.cal, color: new Color(e.color), identifier: e.calId } });
  const day = (n) => { const d = new Date(); d.setHours(0, 0, 0, 0); d.setDate(d.getDate() + n); return d; };
  const between = async (a, b, cals) => (await call("events", { from: ISO(a), to: ISO(b), cals: cals && cals.length ? cals.map((c) => c.identifier) : undefined })).map(ev);
  const CalendarEvent = { between, today: (c) => between(day(0), day(1), c), tomorrow: (c) => between(day(1), day(2), c), yesterday: (c) => between(day(-1), day(0), c),
    thisWeek: (c) => { const o = new Date().getDay(); return between(day(-o), day(7 - o), c); }, nextWeek: (c) => { const o = new Date().getDay(); return between(day(7 - o), day(14 - o), c); } };
  const Calendar = { forEvents: async () => (await call("calendars")).map((c) => ({ title: c.title, identifier: c.id, color: new Color(c.color) })) };
  const rem = async (f) => (await call("reminders")).map((r) => Object.assign({}, r, { dueDate: r.due ? new Date(r.due) : null, isCompleted: false, calendar: { title: r.cal, color: new Color(r.color) } })).filter(f);
  const Reminder = { allIncomplete: () => rem(() => true), incomplete: () => rem(() => true), incompleteDueToday: () => rem((r) => r.dueDate && r.dueDate >= day(0) && r.dueDate < day(1)), allDueToday: () => rem((r) => r.dueDate && r.dueDate >= day(0) && r.dueDate < day(1)) };
  const Location = { current: () => call("location"), setAccuracyToBest() {}, setAccuracyToTenMeters() {}, setAccuracyToHundredMeters() {}, setAccuracyToKilometer() {}, setAccuracyToThreeKilometers() {}, reverseGeocode: (a, b) => call("geocode", { lat: a, lon: b }) };

  const hk = (kind) => async () => (await call("health", { kind, days: 1 }))[0].value;
  const Health = { steps: hk("steps"), distance: hk("distance"), activeEnergy: hk("activeEnergy"), exerciseMinutes: hk("exerciseMinutes"), flights: hk("flights"),
    history: async (kind, days) => (await call("health", { kind, days })).map((d) => ({ date: new Date(d.date), value: d.value })) };

  const info = sync("device"); const Device = { screenSize: () => new Size(info.w, info.h), screenResolution: () => new Size(info.w * info.scale, info.h * info.scale), screenScale: () => info.scale, isUsingDarkAppearance: () => info.dark, locale: () => info.locale, language: () => info.language, model: () => info.model, name: () => info.name, systemName: () => "iOS", systemVersion: () => info.version, isPhone: () => true, isPad: () => false, batteryLevel: () => info.battery, isCharging: () => info.charging, isFullyCharged: () => info.battery >= 1, isInPortrait: () => true };

  class Alert { constructor() { this.title = ""; this.message = ""; this._a = []; this._c = null; this._f = []; }
    addAction(t) { this._a.push(t); } addDestructiveAction(t) { this._a.push(t); } addCancelAction(t) { this._c = t; } addTextField(p, t) { this._f.push({ p: p || "", t: t || "" }); } textFieldValue(i) { return this._v ? this._v[i] : null; }
    async present() { const r = await call("alert", { title: this.title || "", message: this.message || "", actions: this._a, cancel: this._c || undefined, fields: this._f }); this._v = r.values; return r.index; } presentAlert() { return this.present(); } presentSheet() { return this.present(); } }

  class Timer { constructor() { this.timeInterval = 0; this.repeats = false; } schedule(cb) { this._on = true; const tick = () => call("sleep", { ms: this.timeInterval }).then(() => { if (!this._on) return; cb(); if (this.repeats) tick(); }); tick(); } invalidate() { this._on = false; }
    static schedule(ms, rep, cb) { const t = new Timer(); t.timeInterval = ms; t.repeats = rep; t.schedule(cb); return t; } }
  g.setTimeout = (cb, ms) => Timer.schedule(ms || 0, false, cb); g.clearTimeout = (t) => t && t.invalidate();

  const boot = JSON.parse(g.__boot); let widget = null;
  g.config = { runsInWidget: boot.inWidget, runsInApp: !boot.inWidget, runsWithSiri: false, runsInActionExtension: false, runsInNotification: false, runsFromHomeScreen: false, runsInAccessoryWidget: false, widgetFamily: boot.inWidget ? boot.family : null };
  g.args = { widgetParameter: boot.param || null, shortcutParameter: null, queryParameters: {}, plainTexts: [], urls: [], images: [], fileURLs: [], all: [], notification: null };
  const Script = { name: () => boot.name, setWidget: (w) => { widget = w; }, complete() {}, setShortcutOutput() {} };
  const Safari = { open: (u) => { call("open", { url: u }); }, openInApp: (u) => call("open", { url: u }) };
  const Pasteboard = { copy: (s) => { sync("copyText", { s: String(s) }); }, copyString: (s) => { sync("copyText", { s: String(s) }); } };
  g.importModule = () => { throw new Error("importModule isn't supported yet"); };
  g.__result = () => (widget ? JSON.stringify(widget._root()) : "");
  Object.assign(g, { Point, Size, Rect, Color, Font, Image, SFSymbol, Data, Path, DrawContext, LinearGradient, WidgetText, WidgetDate, WidgetImage, WidgetSpacer, WidgetStack, ListWidget, FileManager, Request, DateFormatter, RelativeDateTimeFormatter, CalendarEvent, Calendar, Reminder, Health, Location, Device, Alert, Timer, Script, Safari, Pasteboard });
  g.UUID = { string: () => sync("uuid") };
})(globalThis);
