// Exercises the same pieces the weather widgets use.
const C = { text: Color.dynamic(new Color("#111113"), new Color("#F5F5F7")), muted: Color.dynamic(new Color("#000000", 0.57), new Color("#FFFFFF", 0.56)), card: new Color("#000000", 0.05), blue: new Color("#3B6FD8") };
const url = "https://api.open-meteo.com/v1/forecast?latitude=19.07&longitude=72.88&current=temperature_2m&hourly=temperature_2m,precipitation_probability&forecast_days=2&timezone=auto";
let data = null;
try { data = await new Request(url).loadJSON(); } catch (e) { console.log("offline: " + e); }
const w = new ListWidget();
w.backgroundColor = Color.dynamic(new Color("#FFFFFF"), new Color("#1C1C1E"));
w.setPadding(24, 24, 24, 24);
const W = 364 - 48;
const txt = (p, s, f, c) => { const t = p.addText(String(s)); t.font = f; t.textColor = c; t.lineLimit = 1; return t; };
const sym = (p, n, s, c) => { const f = SFSymbol.named(n); f.applyFont(Font.systemFont(s)); const i = p.addImage(f.image); i.imageSize = new Size(s, s); i.tintColor = c; };
const head = w.addStack(); head.size = new Size(W, 0); head.centerAlignContent(); head.url = "calshow://"; w.url = "maps://";
txt(head, data ? Math.round(data.current.temperature_2m) + "°" : "—°", Font.semiboldSystemFont(52), C.text);
head.addSpacer(14);
const col = head.addStack(); col.layoutVertically(); txt(col, "Mumbai", Font.mediumSystemFont(15), C.text); txt(col, "Live forecast", Font.systemFont(12), C.muted);
head.addSpacer(); sym(head, "sun.max.fill", 40, Color.orange());
w.addSpacer(16);
const row = w.addStack(); row.size = new Size(W, 0);
for (let i = 0; i < 6; i++) { const c = row.addStack(); c.layoutVertically(); c.size = new Size(40, 0); c.spacing = 6;
  for (const f of [(r) => txt(r, i ? i + 9 : "Now", Font.systemFont(11), C.muted), (r) => sym(r, "cloud.rain.fill", 20, C.text), (r) => txt(r, (data ? Math.round(data.hourly.temperature_2m[i + 9]) : 20) + "°", Font.semiboldSystemFont(14), C.text)]) { const r = c.addStack(); r.size = new Size(40, 0); r.addSpacer(); f(r); r.addSpacer(); }
  if (i < 5) row.addSpacer(); }
w.addSpacer(16);
const card = w.addStack(); card.layoutVertically(); card.size = new Size(W, 0); card.setPadding(12, 14, 12, 14); card.cornerRadius = 14; card.backgroundColor = C.card; card.spacing = 8;
const top = card.addStack(); top.centerAlignContent(); sym(top, "drop.fill", 13, C.blue); top.addSpacer(6); txt(top, "Rain from 3 PM", Font.mediumSystemFont(13), C.text); top.addSpacer(); txt(top, "60%", Font.semiboldSystemFont(13), C.blue);
const dc = new DrawContext(); dc.size = new Size(W - 28, 8); dc.opaque = false; dc.respectScreenScale = true;
for (let i = 0; i < 12; i++) { const s = (W - 28 - 33) / 12, p = new Path(); p.addRoundedRect(new Rect(i * (s + 3), 0, s, 8), 2, 2); dc.addPath(p); dc.setFillColor(new Color("#FFFFFF", i > 5 ? 1 : 0.15)); dc.fillPath(); }
const bar = card.addImage(dc.getImage()); bar.imageSize = new Size(W - 28, 8); bar.tintColor = C.blue;
w.addSpacer();
const foot = w.addStack(); foot.size = new Size(W, 5); foot.cornerRadius = 2.5; foot.backgroundColor = C.card; const fill = foot.addStack(); fill.size = new Size(W * 0.6, 5); fill.cornerRadius = 2.5; fill.backgroundColor = Color.green(); foot.addSpacer();
if (config.runsInWidget) Script.setWidget(w); else await w.presentLarge();
Script.complete();
