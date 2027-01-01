// One tile per app, plus a tap on the widget's own background.
const w = new ListWidget(); w.backgroundColor = new Color("#1C1C1E"); w.setPadding(12, 12, 12, 12); w.url = "https://www.example.com";
const L = [["Calendar", "calshow://"], ["Health", "x-apple-health://"], ["Reminders", "x-apple-reminderkit://"], ["Maps", "maps://"], ["Photos", "photos-redirect://"], ["Files", "shareddocuments://"], ["Settings", "App-prefs:"], ["Shortcuts", "shortcuts://"], ["Fitness", "fitnessapp://"], ["Messages", "sms:"], ["News", "applenews://"], ["Weather", "weather://"]];
for (let i = 0; i < L.length; i += 3) {
  const r = w.addStack(); r.spacing = 6;
  for (const [n, u] of L.slice(i, i + 3)) { const c = r.addStack(); c.size = new Size(104, 52); c.backgroundColor = new Color("#3A3A3C"); c.cornerRadius = 8; c.centerAlignContent(); c.url = u;
    const t = c.addText("open " + n); t.font = Font.systemFont(11); t.textColor = Color.white(); }
  w.addSpacer();
}
const b = w.addText("open background"); b.font = Font.systemFont(12); b.textColor = Color.gray();
if (config.runsInWidget) Script.setWidget(w); else await w.presentLarge();
Script.complete();
