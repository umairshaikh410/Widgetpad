// A first widget. Tap Run to preview it.
const w = new ListWidget();
w.backgroundColor = new Color("#FF9500");
const t = w.addText("It works");
t.font = Font.boldSystemFont(28);
t.textColor = Color.white();
w.addSpacer(6);
const d = w.addText(config.widgetFamily || "preview");
d.textColor = Color.white();

if (config.runsInWidget) Script.setWidget(w);
else await w.presentLarge();
Script.complete();