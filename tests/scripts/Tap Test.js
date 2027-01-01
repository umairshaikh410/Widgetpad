// Every tap method against three links.
const w = new ListWidget(); w.backgroundColor = new Color("#1C1C1E"); w.setPadding(12, 12, 12, 12);
const M = ["intent", "system", "activity", "main", "env", "workspace", "raw", "app"], L = [["cal", "calshow://"], ["health", "x-apple-health://"], ["web", "https://www.example.com"]];
for (const m of M) {
  const r = w.addStack(); r.spacing = 6;
  for (const [n, u] of L) { const c = r.addStack(); c.size = new Size(104, 38); c.backgroundColor = new Color("#3A3A3C"); c.cornerRadius = 8; c.centerAlignContent(); c.url = u; c.tapMethod = m;
    const t = c.addText(m + "-" + n); t.font = Font.systemFont(11); t.textColor = Color.white(); }
  w.addSpacer();
}
if (config.runsInWidget) Script.setWidget(w); else await w.presentLarge();
Script.complete();
