// Reads steps the way the older Scriptable widgets do, from steps.json.
const fm = FileManager.local();
const p = fm.joinPath(fm.documentsDirectory(), "weather-cal/steps.json");
const w = new ListWidget(); w.backgroundColor = Color.white();
const t = w.addText(fm.fileExists(p) ? fm.readString(p) : "no file"); t.textColor = Color.black(); t.font = Font.systemFont(14);
if (config.runsInWidget) Script.setWidget(w); else await w.presentMedium();
Script.complete();
