.pragma library
// Panel navigation every Phosphor plugin shares: pages (←→, 1–n), the list
// cursor (↑↓), the glance's attention rows, and the key-line vocabulary.

// The standard keys (README "Keys"). A panel names the ones it uses with
// keys(), and may rename a verb ("⏎ start"); the key itself never changes
// meaning: Tab = bar panels, ←→ = pages, ↑↓ = cursor or scroll,
// Enter = open or act, Esc = back, then close, r = check, 1–n = pages.
var KEYS = {
  tab: ["tab", "panels"],
  pages: ["←→", "page"],
  cursor: ["↑↓", "move"],
  scroll: ["↑↓", "scroll"],
  open: ["⏎", "open"],
  act: ["⏎", "act"],
  back: ["esc", "back"],
  close: ["esc", "close"],
  check: ["r", "check"]
}

var DEFAULT_KEYS = [KEYS.tab, KEYS.cursor, KEYS.act, KEYS.back]

// [key, verb] pairs for the named keys, in order. verbs maps a name to a
// replacement verb. Unknown names are skipped.
function keys(names, verbs) {
  var out = []
  var list = names || []
  for (var i = 0; i < list.length; i++) {
    var k = KEYS[list[i]]
    if (!k) continue
    var v = verbs && verbs[list[i]] !== undefined ? String(verbs[list[i]]) : k[1]
    out.push([k[0], v])
  }
  return out
}

// The number keys for n pages: ["1–3", "page"].
function numbers(n, verb) {
  var count = Math.max(1, Math.floor(Number(n) || 1))
  return [count === 1 ? "1" : "1–" + count, verb === undefined ? "page" : String(verb)]
}

// The key line's text. Each pair is held together with no-break spaces and
// the separator dot stays on the line it ends, so a wrapped line breaks only
// between pairs.
function keyText(pairs) {
  return (pairs || []).map(function(k) {
    return k[1] ? k[0] + " " + k[1] : String(k[0])
  }).join(" · ")
}

// The page `dir` steps from `current`, wrapping. An unknown current page
// counts as the first.
function step(pages, current, dir) {
  var list = pages || []
  var len = list.length
  if (len === 0) return ""
  var idx = list.indexOf(current)
  if (idx < 0) idx = 0
  var d = Math.round(Number(dir) || 0)
  return list[((idx + d) % len + len) % len]
}

// The page a number key picks (1-based), or "".
function forKey(pages, text) {
  var list = pages || []
  if (!/^[1-9]$/.test(String(text))) return ""
  var idx = Number(text)
  return idx <= list.length ? list[idx - 1] : ""
}

// The list cursor: -1 is "none yet", and the first move lands on row 0.
function moveCursor(current, dir, count) {
  if (!(count > 0)) return -1
  if (current < 0) return 0
  return Math.max(0, Math.min(count - 1, current + dir))
}

// Alert levels, worst first. A note is shown in the glance but never
// colours the bar.
var LEVELS = ["fault", "warn", "note"]
var MAX_ATTENTION = 3

// A JS array from a list QML may hand over as a sequence (a list property,
// or an array set through a property map).
function toArray(list) {
  if (!list || typeof list === "string" || typeof list.length !== "number") return []
  return Array.prototype.slice.call(list)
}

// The glance's attention rows: worst first, in their own order within a
// level, at most max (3). more counts the rest.
function attention(alerts, max) {
  var list = toArray(alerts)
  var rank = function(a) {
    var r = LEVELS.indexOf(a && a.level)
    return r < 0 ? LEVELS.length : r
  }
  var indexed = list.map(function(a, i) { return { a: a, i: i } })
  indexed.sort(function(x, y) {
    var d = rank(x.a) - rank(y.a)
    return d !== 0 ? d : x.i - y.i
  })
  var n = Math.max(0, max === undefined ? MAX_ATTENTION : max)
  var rows = indexed.slice(0, n).map(function(x) { return x.a })
  return { rows: rows, more: list.length - rows.length }
}

// The bar strip's state for a list of alerts: "fault", "warn" or "" (ok).
// Notes never colour the bar.
function barLevel(alerts) {
  var level = ""
  var list = toArray(alerts)
  for (var i = 0; i < list.length; i++) {
    var l = list[i] && list[i].level
    if (l === "fault") return "fault"
    if (l === "warn") level = "warn"
  }
  return level
}
