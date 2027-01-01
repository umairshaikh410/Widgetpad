// Today's steps from Apple Health. Tap to open Health.
const GOAL = 10000;
const dark = (l, d) => Color.dynamic(new Color(l), new Color(d));
const text = dark("#111113", "#F5F5F7"), muted = dark("#6E6E73", "#98989D"), line = dark("#E9E9EB", "#3A3A3C");
const week = await Health.history("steps", 7);
const today = week[week.length - 1].value;

const w = new ListWidget();
w.backgroundColor = dark("#FFFFFF", "#1C1C1E");
w.setPadding(18, 18, 18, 18);
w.url = "x-apple-health://";
const a = w.addText("Steps"); a.font = Font.mediumSystemFont(13); a.textColor = muted;
const b = w.addText(Math.round(today).toLocaleString()); b.font = Font.boldRoundedSystemFont(34); b.textColor = text; b.minimumScaleFactor = 0.6; b.lineLimit = 1;
const c = w.addText(`${Math.round((today / GOAL) * 100)}% of ${GOAL.toLocaleString()}`); c.font = Font.systemFont(12); c.textColor = muted;
w.addSpacer();
const top = Math.max(GOAL, ...week.map((d) => d.value));
const row = w.addStack(); row.bottomAlignContent();
week.forEach((d, i) => {
  const bar = row.addStack();
  bar.size = new Size(12, Math.max(4, (44 * d.value) / top));
  bar.cornerRadius = 4;
  bar.backgroundColor = i === 6 ? Color.green() : line;
  if (i < 6) row.addSpacer();
});
w.refreshAfterDate = new Date(Date.now() + 15 * 60000);
if (config.runsInWidget) Script.setWidget(w); else await w.presentSmall();
Script.complete();
