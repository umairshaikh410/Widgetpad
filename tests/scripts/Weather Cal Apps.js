// Weather Cal Apps: an Extra large (4x6) Scriptable widget for iPhone, iOS 27+.
// Weather and the next hours on top, a rain timeline, this month's calendar, steps,
// and a row of 8 app shortcuts at the bottom.
// Runs in Scriptable and in WidgetPad. In WidgetPad, steps come straight from Apple Health
// and the 8 tiles are app slots you can reassign in Edit Widget.
// Built on the same code as the Month and Agenda widget. Works on Light, Dark, Clear and
// Tinted Home Screens: text and fills use opacity, so they still read when iOS tints them.

// ---------- settings ----------
const USE_24H = false;          // 24-hour times
const USE_FAHRENHEIT = false;   // °F instead of °C
const WEEK_STARTS_MONDAY = true;
const STEP_GOAL = 10000;
const RAIN_THRESHOLD = 40;      // % chance that counts as "rain"

// ---------- tap targets ----------
const URLS = {
  weather: "weather://",          // Apple Weather
  calendar: "calshow://",
  steps: "x-apple-health://",     // Health
};

// ---------- app shortcuts (bottom row) ----------
// Each one opens its app when tapped. Change the name, link or icon to swap an app.
// The icon is an SF Symbol name; run the script in Scriptable to use your own images instead.
const APPS = [
  { name: "App Store", url: "itms-apps://", icon: "arrow.down.circle" },
  { name: "FaceTime", url: "facetime://", icon: "video" },
  { name: "Settings", url: "App-prefs:", icon: "gearshape" },
  { name: "Figma", url: "figma://", icon: "pencil.tip" },
  { name: "Messages", url: "sms://", icon: "message" },
  { name: "Photos", url: "photos-redirect://", icon: "photo" },
  { name: "Reddit", url: "reddit://", icon: "bubble.left.and.bubble.right" },
  { name: "Instagram", url: "instagram://", icon: "camera" },
];

// ---------- storage and steps from Shortcuts ----------
// Scriptable can't read Health. A Shortcuts automation runs this script with today's
// step count as its parameter; the count is saved and the widget reads it. Steps saved
// for the Month and Agenda widget are picked up too, so one automation can feed both.
const fm = FileManager.local();
const docs = fm.documentsDirectory();
const dir = fm.joinPath(docs, "weather-cal-apps");
if (!fm.fileExists(dir)) fm.createDirectory(dir);
const STEPS_FILE = fm.joinPath(dir, "steps.json");
const STEP_FILES = [STEPS_FILE, fm.joinPath(fm.joinPath(docs, "month-agenda"), "steps.json"),
  fm.joinPath(fm.joinPath(docs, "weather-cal"), "steps.json")];
const ICON_DIR = fm.joinPath(dir, "icons");
if (!fm.fileExists(ICON_DIR)) fm.createDirectory(ICON_DIR);
const iconFile = (app) => fm.joinPath(ICON_DIR, app.name.replace(/[^A-Za-z0-9]/g, "") + ".png");
const CACHE_FILE = fm.joinPath(dir, "weather.json");

const todayKey = (d = new Date()) => `${d.getFullYear()}-${d.getMonth() + 1}-${d.getDate()}`;

// The older Run Script action passes the count as "Parameter"; the newer one, with
// Input Type set to Text, passes it as text. Either works.
const STEP_INPUT = args.shortcutParameter !== null && args.shortcutParameter !== undefined && args.shortcutParameter !== ""
  ? args.shortcutParameter
  : (args.plainTexts && args.plainTexts.length ? args.plainTexts[0] : null);
const FROM_SHORTCUT = STEP_INPUT !== null && /[0-9]/.test(String(STEP_INPUT));
function saveSteps(param) {
  const n = Math.round(Number(String(param).replace(/[^0-9.]/g, "")) || 0);
  fm.writeString(STEPS_FILE, JSON.stringify({ day: todayKey(), steps: n }));
  return n;
}
// WidgetPad reads Apple Health directly; Scriptable falls back to the saved count.
async function getSteps() {
  if (typeof Health !== "undefined" && Health && typeof Health.steps === "function") {
    try {
      const n = await Health.steps();
      if (typeof n === "number" && !isNaN(n)) return Math.round(n);
    } catch (e) {}
  }
  return readSteps();
}
function readSteps() {
  let best = null;
  for (const f of STEP_FILES) {
    if (!fm.fileExists(f)) continue;
    try {
      const s = JSON.parse(fm.readString(f));
      if (s.day === todayKey()) best = Math.max(best || 0, s.steps);
    } catch (e) {}
  }
  return best;
}

// ---------- palette ----------
const dyn = (l, d) => Color.dynamic(l, d);
const C = {
  bg: dyn(new Color("#FFFFFF"), new Color("#1C1C1E")),
  text: dyn(new Color("#111113"), new Color("#F5F5F7")),
  muted: dyn(new Color("#000000", 0.57), new Color("#FFFFFF", 0.56)),
  faint: dyn(new Color("#000000", 0.36), new Color("#FFFFFF", 0.32)),
  line: dyn(new Color("#000000", 0.075), new Color("#FFFFFF", 0.09)),
  card: dyn(new Color("#000000", 0.035), new Color("#FFFFFF", 0.05)),
  fill: dyn(new Color("#000000", 0.1), new Color("#FFFFFF", 0.16)),
  blue: dyn(new Color("#3B6FD8"), new Color("#6E9BF5")),
  green: dyn(new Color("#2E9E6A"), new Color("#4FC48D")),
  orange: dyn(new Color("#D9822B"), new Color("#F0A257")),
};

// ---------- sizing: designed at 364 x 594 pt, scaled to this iPhone ----------
function widgetWidth() {
  const s = Device.screenSize();
  const key = Math.round(Math.min(s.width, s.height)) + "x" + Math.round(Math.max(s.width, s.height));
  const widths = {
    "440x956": 364, "430x932": 364, "428x926": 364, "414x896": 360, "402x874": 350,
    "393x852": 338, "390x844": 338, "375x812": 329, "360x780": 329, "414x736": 348,
    "375x667": 321, "320x568": 292,
  };
  return widths[key] || 364;
}
const S = widgetWidth() / 364;
const px = (n) => n * S;
const PAD = px(28);
const CONTENT_W = px(364) - 2 * PAD;
const CELL = px(24);

// ---------- helpers (same as Month and Agenda) ----------
function text(parent, str, font, color, lines = 1) {
  const t = parent.addText(String(str));
  t.font = font;
  t.textColor = color;
  t.lineLimit = lines;
  return t;
}
function symbol(parent, name, size, color) {
  const sf = SFSymbol.named(name) || SFSymbol.named("circle");
  sf.applyFont(Font.systemFont(size));
  const img = parent.addImage(sf.image);
  img.imageSize = new Size(size, size);
  img.tintColor = color;
  return img;
}
function hairline(parent) {
  const l = parent.addStack();
  l.size = new Size(CONTENT_W, 1);
  l.backgroundColor = C.line;
}
function addCells(row, count, height, build) {
  for (let i = 0; i < count; i++) {
    const c = row.addStack();
    c.size = new Size(CELL, height);
    c.centerAlignContent();
    build(c, i);
    if (i < count - 1) row.addSpacer();
  }
}
const sameDay = (a, b) => a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate();
function hourLabel(d, withSuffix) {
  const df = new DateFormatter();
  df.dateFormat = USE_24H ? "H" : withSuffix ? "h a" : "h";
  return df.string(d);
}

// ---------- weather (same request as Month and Agenda, plus hourly temperatures) ----------
const WMO = (code, day) => {
  if (code === 0) return ["Clear", day ? "sun.max.fill" : "moon.stars.fill", day];
  if (code <= 2) return [code === 1 ? "Mainly clear" : "Partly cloudy", day ? "cloud.sun.fill" : "cloud.moon.fill", day];
  if (code === 3) return ["Overcast", "cloud.fill", false];
  if (code <= 48) return ["Fog", "cloud.fog.fill", false];
  if (code <= 57) return ["Drizzle", "cloud.drizzle.fill", false];
  if (code <= 67) return ["Rain", "cloud.rain.fill", false];
  if (code <= 77) return ["Snow", "cloud.snow.fill", false];
  if (code <= 82) return ["Showers", "cloud.heavyrain.fill", false];
  if (code <= 86) return ["Snow showers", "cloud.snow.fill", false];
  return ["Thunderstorm", "cloud.bolt.rain.fill", false];
};

async function getWeather() {
  let cache = null;
  try { if (fm.fileExists(CACHE_FILE)) cache = JSON.parse(fm.readString(CACHE_FILE)); } catch (e) {}
  try {
    let loc = cache && cache.loc;
    try {
      Location.setAccuracyToThreeKilometers();
      const l = await Location.current();
      loc = { lat: l.latitude, lon: l.longitude };
    } catch (e) { /* keep the last known location */ }
    if (!loc) throw new Error("no location");
    const unit = USE_FAHRENHEIT ? "&temperature_unit=fahrenheit" : "";
    const url = `https://api.open-meteo.com/v1/forecast?latitude=${loc.lat}&longitude=${loc.lon}` +
      `&current=temperature_2m,apparent_temperature,weather_code,is_day` +
      `&hourly=temperature_2m,weather_code,is_day,precipitation_probability` +
      `&daily=temperature_2m_max,temperature_2m_min&forecast_days=2&timezone=auto${unit}`;
    const data = await new Request(url).loadJSON();
    if (!data || !data.current || !data.hourly || !data.daily) throw new Error("bad forecast");
    fm.writeString(CACHE_FILE, JSON.stringify({ loc, data, at: Date.now() }));
    return data;
  } catch (e) {
    return cache ? cache.data : null;
  }
}

function nextHours(data, now, count) {
  const out = [];
  const start = new Date(now); start.setMinutes(0, 0, 0);
  for (let i = 0; i < data.hourly.time.length && out.length < count; i++) {
    const t = new Date(data.hourly.time[i]);
    if (t < start) continue;
    out.push({
      t, temp: data.hourly.temperature_2m[i], code: data.hourly.weather_code[i],
      day: data.hourly.is_day[i] === 1, rain: data.hourly.precipitation_probability[i] || 0,
    });
  }
  return out;
}

function rainSummary(hours) {
  const first = hours.findIndex((h) => h.rain >= RAIN_THRESHOLD);
  const max = hours.length ? Math.max(...hours.map((h) => h.rain)) : 0;
  if (first < 0) return { label: "No rain in the next 12 hours", pct: max };
  let last = first;
  while (last + 1 < hours.length && hours[last + 1].rain >= RAIN_THRESHOLD) last++;
  const peak = Math.max(...hours.slice(first, last + 1).map((h) => h.rain));
  const until = last + 1 >= hours.length ? "later" : hourLabel(new Date(hours[last].t.getTime() + 3600e3), true);
  const label = first === 0 ? `Rain until ${until}` : `Rain from ${hourLabel(hours[first].t, true)} to ${until}`;
  return { label, pct: peak };
}

// The 12 rain segments as one small image. Drawn white and tinted, so it follows dark mode.
function rainBar(hours, width, height) {
  const dc = new DrawContext();
  dc.size = new Size(width, height);
  dc.opaque = false;
  dc.respectScreenScale = true;
  const gap = px(3);
  const seg = (width - gap * 11) / 12;
  for (let i = 0; i < 12; i++) {
    const p = hours[i] ? hours[i].rain : 0;
    const alpha = p >= Math.max(50, RAIN_THRESHOLD) ? 1 : p >= 25 ? 0.4 : 0.12;
    const path = new Path();
    path.addRoundedRect(new Rect(i * (seg + gap), 0, seg, height), px(2), px(2));
    dc.addPath(path);
    dc.setFillColor(new Color("#FFFFFF", alpha));
    dc.fillPath();
  }
  return dc.getImage();
}

function addWeather(w, data, now) {
  const box = w.addStack();
  box.layoutVertically();
  box.url = URLS.weather;

  const head = box.addStack();
  head.size = new Size(CONTENT_W, 0);
  head.centerAlignContent();
  if (!data) {
    text(head, "—°", Font.semiboldSystemFont(px(46)), C.text);
    head.addSpacer(px(14));
    const col = head.addStack();
    col.layoutVertically();
    text(col, "No weather yet", Font.mediumSystemFont(px(15)), C.text);
    text(col, "Run the script in Scriptable and allow location", Font.systemFont(px(12)), C.muted, 2);
    head.addSpacer();
    return;
  }
  const [name, sym, sunny] = WMO(data.current.weather_code, data.current.is_day === 1);
  text(head, `${Math.round(data.current.temperature_2m)}°`, Font.semiboldSystemFont(px(46)), C.text);
  head.addSpacer(px(14));
  const col = head.addStack();
  col.layoutVertically();
  col.spacing = px(3);
  text(col, name, Font.mediumSystemFont(px(15)), C.text);
  const hi = Math.round(data.daily.temperature_2m_max[0]);
  const lo = Math.round(data.daily.temperature_2m_min[0]);
  text(col, `H ${hi}°  L ${lo}°  ·  Feels ${Math.round(data.current.apparent_temperature)}°`, Font.systemFont(px(12)), C.muted);
  head.addSpacer();
  symbol(head, sym, px(36), sunny ? C.orange : C.text);

  // Next six hours: one column each, spread edge to edge.
  const hours = nextHours(data, now, 12);
  box.addSpacer(px(14));
  const row = box.addStack();
  row.size = new Size(CONTENT_W, 0);
  const n = Math.min(6, hours.length);
  for (let i = 0; i < n; i++) {
    const h = hours[i];
    const c = row.addStack();
    c.layoutVertically();
    c.size = new Size(px(46), 0);
    c.spacing = px(6);
    const line = (fn) => { const r = c.addStack(); r.size = new Size(px(46), 0); r.addSpacer(); fn(r); r.addSpacer(); };
    line((r) => text(r, i === 0 ? "Now" : hourLabel(h.t, false), Font.systemFont(px(11)), C.muted));
    const [, hsym, hsun] = i === 0 ? WMO(data.current.weather_code, data.current.is_day === 1) : WMO(h.code, h.day);
    line((r) => symbol(r, hsym, px(20), hsun ? C.orange : C.text));
    const temp = i === 0 ? data.current.temperature_2m : h.temp;
    line((r) => { const t = text(r, `${Math.round(temp)}°`, Font.semiboldSystemFont(px(14)), C.text); t.minimumScaleFactor = 0.7; });
    if (i < n - 1) row.addSpacer();
  }

  // Rain timeline card
  box.addSpacer(px(12));
  const card = box.addStack();
  card.layoutVertically();
  card.size = new Size(CONTENT_W, 0);
  card.setPadding(px(10), px(14), px(10), px(14));
  card.cornerRadius = px(14);
  card.backgroundColor = C.card;
  card.spacing = px(8);
  const r = rainSummary(hours);
  const top = card.addStack();
  top.centerAlignContent();
  symbol(top, "drop.fill", px(13), C.blue);
  top.addSpacer(px(6));
  text(top, r.label, Font.mediumSystemFont(px(13)), C.text);
  top.addSpacer();
  text(top, `${r.pct}%`, Font.semiboldSystemFont(px(13)), C.blue);

  const barW = CONTENT_W - px(28);
  const bar = card.addImage(rainBar(hours, barW, px(8)));
  bar.imageSize = new Size(barW, px(8));
  bar.tintColor = C.blue;

}

// ---------- month (same grid as Month and Agenda, slightly shorter rows) ----------
function addMonth(w, now, rowH) {
  const box = w.addStack();
  box.layoutVertically();
  box.url = URLS.calendar;

  const head = box.addStack();
  head.size = new Size(CONTENT_W, 0);
  const mf = new DateFormatter(); mf.dateFormat = "MMMM";
  text(head, mf.string(now), Font.semiboldSystemFont(px(15)), C.text);
  head.addSpacer(px(6));
  text(head, now.getFullYear(), Font.systemFont(px(15)), C.muted);
  head.addSpacer();

  box.addSpacer(px(8));
  const names = WEEK_STARTS_MONDAY ? ["M", "T", "W", "T", "F", "S", "S"] : ["S", "M", "T", "W", "T", "F", "S"];
  const wk = box.addStack();
  wk.size = new Size(CONTENT_W, px(14));
  addCells(wk, 7, px(14), (c, i) => text(c, names[i], Font.mediumSystemFont(px(11)), C.muted));

  box.addSpacer(px(4));
  const first = new Date(now.getFullYear(), now.getMonth(), 1);
  const offset = WEEK_STARTS_MONDAY ? (first.getDay() + 6) % 7 : first.getDay();
  const weeks = Math.ceil((offset + new Date(now.getFullYear(), now.getMonth() + 1, 0).getDate()) / 7);
  const grid = box.addStack();
  grid.layoutVertically();
  grid.spacing = px(2);
  for (let r = 0; r < weeks; r++) {
    const row = grid.addStack();
    row.size = new Size(CONTENT_W, rowH);
    addCells(row, 7, rowH, (cell, c) => {
      const d = new Date(now.getFullYear(), now.getMonth(), 1 - offset + r * 7 + c);
      const inMonth = d.getMonth() === now.getMonth();
      if (inMonth && sameDay(d, now)) {
        const dot = cell.addStack();
        dot.size = new Size(CELL, CELL);
        dot.cornerRadius = CELL / 2;
        dot.backgroundColor = C.fill;
        dot.centerAlignContent();
        text(dot, d.getDate(), Font.semiboldSystemFont(px(13)), C.text);
      } else {
        text(cell, d.getDate(), Font.systemFont(px(13)), inMonth ? C.text : C.faint);
      }
    });
  }
}

// ---------- steps (same bar as Month and Agenda) ----------
function addSteps(w, steps) {
  const box = w.addStack();
  box.layoutVertically();
  box.url = URLS.steps;
  box.spacing = px(8);
  const pct = steps === null ? 0 : Math.min(1, steps / STEP_GOAL);

  const row = box.addStack();
  row.size = new Size(CONTENT_W, 0);
  row.centerAlignContent();
  symbol(row, "shoeprints.fill", px(14), C.green);
  row.addSpacer(px(6));
  text(row, steps === null ? "— steps" : `${steps.toLocaleString()} steps`, Font.semiboldSystemFont(px(13)), C.text);
  row.addSpacer();
  text(row, `${Math.round(pct * 100)}% of ${STEP_GOAL.toLocaleString()}`, Font.systemFont(px(12)), C.muted);

  const track = box.addStack();
  track.size = new Size(CONTENT_W, px(5));
  track.cornerRadius = px(2.5);
  track.backgroundColor = C.line;
  if (pct > 0) {
    const fill = track.addStack();
    fill.size = new Size(Math.max(px(5), CONTENT_W * pct), px(5));
    fill.cornerRadius = px(2.5);
    fill.backgroundColor = C.green;
  }
  track.addSpacer();
}

// ---------- app row ----------
function addApps(w) {
  const row = w.addStack();
  row.size = new Size(CONTENT_W, px(32));
  APPS.slice(0, 8).forEach((app, i) => {
    const custom = iconFile(app);
    if (fm.fileExists(custom)) {
      // Your own icon image, cropped to a rounded square.
      const holder = row.addStack();
      holder.size = new Size(px(32), px(32));
      holder.url = app.url;
      holder.appSlot = i + 1;   // WidgetPad: slot you can reassign in Edit Widget
      const img = holder.addImage(fm.readImage(custom));
      img.imageSize = new Size(px(32), px(32));
      img.cornerRadius = px(9);
    } else {
      const tile = row.addStack();
      tile.size = new Size(px(32), px(32));
      tile.cornerRadius = px(9);
      tile.backgroundColor = C.card;
      tile.centerAlignContent();
      tile.url = app.url;
      tile.appSlot = i + 1;     // WidgetPad: slot you can reassign in Edit Widget
      symbol(tile, app.icon, px(16), C.text);
    }
    if (i < Math.min(8, APPS.length) - 1) row.addSpacer();
  });
}

// ---------- your own icons (run the script in Scriptable) ----------
// Pick a picture for an app; it's cropped to a small square and stored with the script.
async function setIcon() {
  const pick = new Alert();
  pick.title = "Which app?";
  APPS.forEach((a) => pick.addAction(a.name));
  pick.addCancelAction("Cancel");
  const i = await pick.presentSheet();
  if (i < 0) return;
  let photo;
  try { photo = await Photos.fromLibrary(); } catch (e) { return; }
  const side = Math.min(photo.size.width, photo.size.height);
  const dc = new DrawContext();
  dc.size = new Size(120, 120);
  dc.respectScreenScale = false;
  const scale = 120 / side;
  const w = photo.size.width * scale, h = photo.size.height * scale;
  dc.drawImageInRect(photo, new Rect((120 - w) / 2, (120 - h) / 2, w, h));
  fm.writeImage(iconFile(APPS[i]), dc.getImage());
}
function resetIcons() {
  for (const a of APPS) if (fm.fileExists(iconFile(a))) fm.remove(iconFile(a));
}

// ---------- build ----------
async function build() {
  const now = new Date();
  const first = new Date(now.getFullYear(), now.getMonth(), 1);
  const offset = WEEK_STARTS_MONDAY ? (first.getDay() + 6) % 7 : first.getDay();
  const weeks = Math.ceil((offset + new Date(now.getFullYear(), now.getMonth() + 1, 0).getDate()) / 7);
  const weather = await getWeather();

  const w = new ListWidget();
  w.backgroundColor = C.bg;
  w.setPadding(PAD, PAD, PAD, PAD);

  addWeather(w, weather, now);
  w.addSpacer(px(weeks === 6 ? 12 : 16));
  hairline(w);
  w.addSpacer(px(weeks === 6 ? 10 : 14));
  addMonth(w, now, px(weeks === 6 ? 22 : 24));
  w.addSpacer();
  addSteps(w, await getSteps());
  w.addSpacer(px(14));
  addApps(w);

  // Ask iOS to refresh in 15 minutes (iOS decides the final timing).
  w.refreshAfterDate = new Date(now.getTime() + 15 * 60e3);
  w.url = URLS.weather;
  return w;
}

if (FROM_SHORTCUT) {
  // Run by the Shortcuts automation: just store today's steps.
  Script.setShortcutOutput(`Saved ${saveSteps(STEP_INPUT)} steps`);
} else {
  if (config.runsInWidget) {
    Script.setWidget(await build());
  } else {
    const menu = new Alert();
    menu.title = "Weather Cal Apps";
    menu.addAction("Preview");
    menu.addAction("Use my own icon for an app");
    menu.addAction("Go back to the simple icons");
    menu.addCancelAction("Close");
    const choice = await menu.presentSheet();
    if (choice === 1) await setIcon();
    if (choice === 2) resetIcons();
    // Preview at Large size: Scriptable only previews Extra large on iPad.
    if (choice >= 0) await (await build()).presentLarge();
  }
}
Script.complete();