// Two Settings links through every tap method.
const w = new ListWidget(); w.backgroundColor = new Color("#1C1C1E"); w.setPadding(12, 12, 12, 12);
for (const m of ["direct", "background", "widget", "app"]) {
  const r = w.addStack(); r.spacing = 8;
  ["App-prefs:", "App-prefs:root=General"].forEach((u, i) => { const c = r.addStack(); c.size = new Size(150, 60); c.backgroundColor = new Color("#3A3A3C"); c.cornerRadius = 8; c.centerAlignContent(); c.url = u; c.tapMethod = m;
    const t = c.addText(m + " " + (i + 1)); t.font = Font.systemFont(13); t.textColor = Color.white(); });
  w.addSpacer();
}
if (config.runsInWidget) Script.setWidget(w); else await w.presentLarge();
Script.complete();
