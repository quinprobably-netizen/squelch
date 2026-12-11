"use strict"

// Phosphor rules for this plugin's own QML (the vendored kit has its own
// lint in qathode): no hard-coded colours, the shell's singletons qualified
// (QtQuick's Color shadows qs.Commons' Color), square corners, no shader or
// layer effects, the kit imported rather than re-implemented, no heavy
// imports, nothing that ticks while the panel is shut, the 380 px panel built
// lazily, and no local type that shadows a kit or Qt type.

const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")

const pluginDir = path.join(__dirname, "..")
const files = ["Panel.qml", "SquelchService.qml"]
for (const dir of ["components", "pages"]) {
  const dirPath = path.join(pluginDir, dir)
  if (!fs.existsSync(dirPath)) continue
  for (const f of fs.readdirSync(dirPath)) if (f.endsWith(".qml")) files.push(path.join(dir, f))
}
const sources = files.map((f) => [f, fs.readFileSync(path.join(pluginDir, f), "utf8")])
const read = (f) => fs.readFileSync(path.join(pluginDir, f), "utf8")
const KIT = fs.readdirSync(path.join(pluginDir, "lib/qathode")).filter((f) => f.endsWith(".qml")).map((f) => f.replace(/\.qml$/, ""))

test("no hex colours: every colour comes from the theme through Phos", () => {
  for (const [f, s] of sources) assert.doesNotMatch(s, /#[0-9a-fA-F]{3,8}\b/, f)
  for (const [f, s] of sources) assert.doesNotMatch(s, /Qt\.rgba\(\s*[0-9]/, f)
})

test("qs.Commons is always imported qualified", () => {
  for (const [f, s] of sources) assert.doesNotMatch(s, /^import qs\.Commons\s*$/m, f)
})

test("square corners and no shader, layer or alpha-tinted fills", () => {
  for (const [f, s] of sources) {
    assert.doesNotMatch(s, /\bradius\s*:/, f)
    assert.doesNotMatch(s, /layer\.enabled|ShaderEffect|MultiEffect/, f)
    assert.doesNotMatch(s, /Qt\.alpha\(/, f)
  }
})

test("the kit is imported where its pieces are used", () => {
  const names = KIT.join("|")
  for (const [f, s] of sources) {
    if (new RegExp("\\b(" + names + ")\\b").test(s)) assert.match(s, /import "(\.\.\/)?lib\/qathode"/, f)
  }
  assert.ok(fs.existsSync(path.join(pluginDir, "lib/qathode/VERSION")))
})

test("no heavy imports: no QtQuick.Controls, Shapes, Effects or Layouts", () => {
  for (const [f, s] of sources) assert.doesNotMatch(s, /^import QtQuick\.(Controls|Shapes|Effects|Layouts)\b/m, f)
})

test("no local type shadows a kit type or a Qt type", () => {
  const qt = ["Text", "Item", "Rectangle", "Row", "Column", "Flow", "Grid", "Image", "Loader", "Timer", "Repeater",
    "Button", "TextField", "TextInput", "Label", "Switch", "Slider", "Frame", "Pane", "Page", "Popup", "ToolTip", "Panel"]
  for (const dir of ["components", "pages"]) {
    for (const f of fs.readdirSync(path.join(pluginDir, dir)).filter((x) => x.endsWith(".qml"))) {
      const name = f.replace(/\.qml$/, "")
      assert.equal(KIT.includes(name), false, dir + "/" + f + " shadows the kit's " + name)
      assert.equal(qt.includes(name), false, dir + "/" + f + " shadows Qt's " + name)
    }
  }
  for (const [f, s] of sources) {
    for (const m of s.matchAll(/^\s*component (\w+)\s*:/gm)) {
      assert.equal(KIT.includes(m[1]) || qt.includes(m[1]), false, f + ": inline component " + m[1])
    }
  }
})

test("nothing of the panel ticks while it is shut: a repeating timer runs only while open or live", () => {
  for (const [f, s] of sources) {
    if (f === "SquelchService.qml") continue // the watcher's own clocks: the backend outlives the panel by design
    for (const m of s.matchAll(/Timer\s*\{([^{}]*)\}/g)) {
      if (!/repeat:\s*true/.test(m[1])) continue
      assert.match(m[1], /running:[^\n]*(opened|live|visible)/, f + ": a repeating Timer must stop when the panel is shut")
    }
    for (const m of s.matchAll(/loops:\s*Animation\.Infinite/g)) assert.fail(f + ": the panel has no ambient motion of its own")
  }
})

test("the panel is the family's 380 px card, built on first open, with the kit's bar strip", () => {
  const panel = read("Panel.qml")
  assert.match(panel, /contentWidth: popup\.fittedContentWidth\(Commons\.Style\.space\(380\)\)/)
  assert.match(panel, /content: panelContent/, "KeyboardPanel builds the content lazily")
  assert.match(panel, /focusTarget: popup\.loadedContent/)
  assert.match(panel, /^\s*BarStrip \{/m)
  assert.match(panel, /^\s*Glance \{/m)
  assert.match(panel, /^\s*PageTabs \{/m)
  assert.match(panel, /^\s*NoCarrier \{/m)
  assert.match(panel, /^\s*KeyLine \{/m)
  assert.match(panel, /^\s*PowerOn \{/m)
  // only the page that is up exists
  assert.match(panel, /Loader \{\s*\n\s*id: pageLoader/)
})

// The shell's KeyboardPanel fades its card with its own `shown`; the harness
// stubs don't model it, so content gated on it (or on any of the card's
// internals) passes every stub test and can open empty in the real shell.
// tools/realshell-check loads the panel in the shell's real KeyboardPanel.
test("the content keys off the panel's own state, never the card's internals", () => {
  for (const [f, s] of sources) {
    assert.doesNotMatch(s, /\.shown\b|typeof \w+\.shown|findPanelCard|panelCard|cardOpaque/, f)
    assert.doesNotMatch(s, /\bpopup\.(?!loadedContent\b|fittedContent(Width|Height)\b|availableCardHeight\b)\w+/, f + " reads only the KeyboardPanel's public API")
  }
  assert.match(read("Panel.qml"), /PowerOn \{[^}]*?active: root\.opened\b/s)
  const qmltest = read("tools/qmltest")
  assert.match(qmltest, /tools\/realshell-check/, "tools/qmltest runs the real-shell check")
  assert.ok(fs.statSync(path.join(pluginDir, "tools/realshell-check")).mode & 0o100, "tools/realshell-check is executable")
})
