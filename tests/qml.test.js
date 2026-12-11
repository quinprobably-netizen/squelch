"use strict"
// Static lint invariants on the QML, Model.js, i18n, and manifest.
// Behavioural component tests run under tests/qml/ via tools/qmltest (qmltestrunner).
const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("fs")
const path = require("path")

const ROOT = path.join(__dirname, "..")
const qmlIn = (dir) => fs.readdirSync(path.join(ROOT, dir)).filter((f) => f.endsWith(".qml")).map((f) => dir + "/" + f)
const FILES = ["Panel.qml", "SquelchService.qml"].concat(qmlIn("components"), qmlIn("pages"))
// The vendored kit draws most of the text (Txt, Caps, GlowText, Kv, ...).
const KIT = qmlIn("lib/qathode")

function read(f) { return fs.readFileSync(path.join(ROOT, f), "utf8") }

// The body of every `Text { ... }` (the type exactly, not TextField or
// TextButton), found by matching braces and skipping strings and comments.
function textBlocks(src) {
  const blocks = []
  const re = /(^|[^A-Za-z0-9_.])Text\s*\{/g
  let m
  while ((m = re.exec(src))) {
    let i = m.index + m[0].length
    let depth = 1
    const start = i
    while (i < src.length && depth > 0) {
      const c = src[i]
      if (c === '"' || c === "'") {
        const q = c
        i++
        while (i < src.length && src[i] !== q) { if (src[i] === "\\") i++; i++ }
      } else if (c === "/" && src[i + 1] === "/") {
        while (i < src.length && src[i] !== "\n") i++
      } else if (c === "{") depth++
      else if (c === "}") depth--
      i++
    }
    blocks.push({ line: src.slice(0, m.index).split("\n").length + (m[1] === "\n" ? 1 : 0), body: src.slice(start, i - 1) })
  }
  return blocks
}

// A block's own properties: nested { } removed.
function ownBody(body) {
  let out = ""
  let depth = 0
  for (const c of body) {
    if (c === "{") depth++
    else if (c === "}") depth--
    else if (depth === 0) out += c
  }
  return out
}

test("every Text is plain text, the panel's and the kit's it draws with", () => {
  let count = 0
  for (const f of FILES.concat(KIT)) {
    for (const b of textBlocks(read(f))) {
      count++
      assert.match(ownBody(b.body), /textFormat:\s*Text\.PlainText/, f + ":" + b.line + " has a Text without textFormat: Text.PlainText")
    }
  }
  assert.ok(count >= 5, "found the Text elements (" + count + ")")
})

test("no shell anywhere: no bash or sh, no -c, no bar.run", () => {
  for (const f of FILES.concat(["Model.js"])) {
    const src = read(f)
    assert.doesNotMatch(src, /["']bash["']/, f)
    assert.doesNotMatch(src, /["']sh["']/, f)
    assert.doesNotMatch(src, /["']-c["']/, f)
    assert.doesNotMatch(src, /\bbar\.run\(/, f)
    assert.doesNotMatch(src, /openUrlExternally/, f)
  }
})

test("durations go through Style.duration, and nothing is eased in or bounced", () => {
  for (const f of FILES) {
    const src = read(f)
    for (const [i, line] of src.split("\n").entries()) {
      if (/^\s*\/\//.test(line)) continue
      if (/\bduration:/.test(line)) assert.match(line, /duration:\s*Style\.duration\([^)]/, f + ":" + (i + 1) + " " + line.trim())
      assert.doesNotMatch(line, /Easing\.(In|InOut|OutIn)(Quad|Cubic|Quart|Quint|Sine|Expo|Circ|Back|Bounce|Elastic)/, f + ":" + (i + 1))
      assert.doesNotMatch(line, /Easing\.OutBounce|Easing\.OutBack|Easing\.OutElastic/, f + ":" + (i + 1))
    }
  }
})

test("durations stay under 300 ms", () => {
  for (const f of FILES) {
    for (const m of read(f).matchAll(/Style\.duration\((\d+)\)/g)) assert.ok(Number(m[1]) <= 300, f + " " + m[1])
  }
})

// Phosphor: the panel itself has no ambient motion. The kit's power-on, the
// bar strip's sweep and pulse and NO CARRIER's static are the only animation,
// and each runs only while it is live (lint.test.js checks the timers).
test("nothing of the panel's own loops", () => {
  assert.deepEqual(FILES.filter((f) => /Animation\.Infinite/.test(read(f))), [])
})

test("Model.js has no QML imports and loads in node", () => {
  const src = read("Model.js")
  assert.doesNotMatch(src, /^\s*import\s/m)
  assert.doesNotMatch(src, /\bQt\./)
  assert.doesNotMatch(src, /\.pragma/)
})

// ---- i18n -----------------------------------------------------------------

function usedKeys() {
  const exact = new Set()
  const prefixes = new Set()
  // the model names the words of the route by key
  for (const m of read("Model.js").matchAll(/"((?:route|hero|fallback|chain|card|wd|glance)\.[A-Za-z0-9.]+)"(\s*\+)?/g)) {
    if (m[2]) prefixes.add(m[1])
    else exact.add(m[1])
  }
  for (const f of FILES) {
    const src = read(f)
    for (const m of src.matchAll(/(?<![A-Za-z0-9_])(?:tn?|tr)\(\s*"([A-Za-z][A-Za-z0-9.]*)"(\s*\+)?/g)) {
      if (m[2]) prefixes.add(m[1])
      else exact.add(m[1])
    }
  }
  return { exact, prefixes }
}

test("every string the QML asks for is in en.json", () => {
  const cat = JSON.parse(fs.readFileSync(path.join(ROOT, "i18n", "en.json"), "utf8"))
  const { exact, prefixes } = usedKeys()
  assert.ok(exact.size > 50)
  for (const k of exact) assert.ok(k in cat, "missing from en.json: " + k)
  for (const p of prefixes) assert.ok(Object.keys(cat).some((k) => k.startsWith(p)), "no keys for the family " + p)
})

test("every string in en.json is used, and plurals carry one and other", () => {
  const cat = JSON.parse(fs.readFileSync(path.join(ROOT, "i18n", "en.json"), "utf8"))
  const { exact, prefixes } = usedKeys()
  for (const k of Object.keys(cat)) {
    const used = exact.has(k) || Array.from(prefixes).some((p) => k.startsWith(p))
    assert.ok(used, "unused in en.json: " + k)
    if (typeof cat[k] === "object") assert.ok("one" in cat[k] && "other" in cat[k], k)
  }
})

test("the keys Model.js hands back for captions, states and tips all have text", () => {
  const cat = JSON.parse(fs.readFileSync(path.join(ROOT, "i18n", "en.json"), "utf8"))
  const Model = require("../Model.js")
  for (const k of ["connecting", "disconnecting", "forgetting", "forget", "enterprise", "hidden", "saved"])
    assert.ok("net.caption." + k in cat, k)
  for (const k of ["connected", "limited", "portal", "nointernet", "offline", "off", "nobackend"]) assert.ok("header.state." + k in cat, k)
  for (const k of ["portal", "limited", "fallback", "unreachable", "bypassed"]) assert.ok("bar." + k in cat, k)
  for (const k of ["router", "quad9", "cloudflare"]) assert.ok("fallback." + k in cat, k)
  for (const k of ["auth", "tls", "unreachable"]) assert.ok("hero.api." + k in cat, k)
  assert.ok(Model.GLYPH.wifi.length === 5)
})

test("the manifest is the one SPEC asks for", () => {
  const m = JSON.parse(read("manifest.json"))
  assert.equal(m.id, "qqq.squelch")
  assert.equal(m.name, "squelch")
  assert.deepEqual(m.kinds, ["bar-widget"])
  assert.equal(m.entryPoints.barWidget, "Panel.qml")
  assert.equal(m.barWidget.category, "Network")
  assert.equal(m.barWidget.defaultSection, "right")
})

test("one watch process: the service is a singleton and Panel never starts a poller", () => {
  assert.match(read("qmldir"), /^singleton SquelchService 1\.0 SquelchService\.qml$/m)
  assert.match(read("SquelchService.qml"), /^pragma Singleton/m)
  assert.doesNotMatch(read("Panel.qml"), /"watch"/)
  assert.equal((read("SquelchService.qml").match(/command = \[bin, "watch"\]/g) || []).length, 1)
})

test("the Text scanner itself: it finds a Text without PlainText and skips TextField", () => {
  const bad = 'Item {\n  Text {\n    text: "a { b }"\n    Rectangle { textFormat: Text.PlainText }\n  }\n  TextField { text: "x" }\n  Text { textFormat: Text.PlainText; text: "ok" }\n}'
  const blocks = textBlocks(bad)
  assert.equal(blocks.length, 2)
  assert.doesNotMatch(ownBody(blocks[0].body), /textFormat:\s*Text\.PlainText/, "a nested child's format does not count")
  assert.match(ownBody(blocks[1].body), /textFormat:\s*Text\.PlainText/)
})
