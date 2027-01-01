// Runs the script commands against a stand-in for the iPhone side.
import fs from "fs"; import vm from "vm";
export async function run(src, { inWidget = true, family = "large", net } = {}) {
  const files = new Map(); let done; const fin = new Promise((r) => (done = r)); const logs = [];
  const g = vm.createContext({});
  const S = { device: () => ({ w: 402, h: 874, scale: 3, dark: false, locale: "en", battery: .5 }), dir: () => "/docs", exists: (p) => files.has(p.path), mkdir: (p) => { files.set(p.path, 1); }, readString: (p) => files.get(p.path), writeString: (p) => { files.set(p.path, p.s); }, symbolExists: () => true, draw: (p) => ({ id: "img", w: p.w, h: p.h }), dateString: (p) => p.f || "date", uuid: () => "u" };
  g.__nLog = (s) => logs.push(s);
  g.__nSync = (f, p) => { try { if (!S[f]) throw new Error("no " + f); return JSON.stringify({ value: S[f](JSON.parse(p)) ?? null }); } catch (e) { return JSON.stringify({ error: e.message }); } };
  g.__nAsync = async (f, id, p) => { p = JSON.parse(p); await null; const ok = (v) => g.__settle(id, true, v === undefined ? "" : JSON.stringify(v));
    if (f === "health") ok([{ date: Date.now(), value: 4200 }]); else if (f === "location") ok({ latitude: 19, longitude: 72 }); else if (f === "http") net ? ok({ status: 200, headers: {}, text: JSON.stringify(net()) }) : g.__settle(id, false, "offline"); else if (f === "events") ok([{ title: "A", start: Date.now(), end: Date.now() + 1, cal: "c", color: "FF0000" }]); else if (f === "sleep") setTimeout(ok, p.ms); else { logs.push(f + ":" + (p.family || "")); ok(); } };
  g.__nDone = (e) => done(e); g.__boot = JSON.stringify({ name: "t", inWidget, family, param: "" });
  vm.runInContext(fs.readFileSync(new URL("../Shared/prelude.js", import.meta.url), "utf8"), g);
  vm.runInContext("globalThis.__main=async function(){" + src + "\n}; __main().then(()=>__nDone(''),e=>__nDone(String(e)))", g);
  const error = await fin; const r = g.__result(); return { error, logs, root: r && JSON.parse(r) };
}
if (process.argv[2]) {
  const now = new Date(); now.setMinutes(0, 0, 0); const time = [...Array(48)].map((_, i) => new Date(+now + i * 36e5).toISOString().slice(0, 16));
  const k = (v) => time.map(() => v); const net = () => ({ current: { temperature_2m: 24, apparent_temperature: 25, weather_code: 2, is_day: 1, relative_humidity_2m: 50, wind_speed_10m: 9 }, hourly: { time, temperature_2m: k(23), weather_code: k(61), is_day: k(1), precipitation_probability: k(60) }, daily: { time: time.slice(0, 2), temperature_2m_max: [30, 30], temperature_2m_min: [20, 20], sunrise: time.slice(0, 2), sunset: time.slice(0, 2), uv_index_max: [5, 5] } });
  for (const f of process.argv.slice(2)) for (const [n, o] of [["widget", { net }], ["offline", {}], ["app", { net, inWidget: false }]]) {
    const r = await run(fs.readFileSync(f, "utf8"), o); let c = 0; (function w(x) { c++; (x?.kids || []).forEach(w); })(r.root);
    console.log(f.split("/").pop(), n, "error=" + (r.error || "none"), "items=" + (r.root ? c : 0), r.logs.join("|")); }
}
