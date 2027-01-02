// Two app slots and one ordinary link, sized for a small widget.
const w = new ListWidget(); w.backgroundColor = new Color("#1C1C1E"); w.setPadding(12, 12, 12, 12);
const r = w.addStack(); r.layoutVertically(); r.spacing = 6;
for (const [n, slot, url] of [["slot one", 1], ["slot two", 2], ["link cal", 0, "calshow://"]]) {
  const c = r.addStack(); c.size = new Size(120, 38); c.backgroundColor = new Color("#3A3A3C"); c.cornerRadius = 10; c.centerAlignContent();
  if (slot) c.appSlot = slot; if (url) c.url = url;
  const t = c.addText(n); t.font = Font.systemFont(13); t.textColor = Color.white();
}
if (config.runsInWidget) Script.setWidget(w); else await w.presentMedium();
Script.complete();
