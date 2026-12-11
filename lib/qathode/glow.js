.pragma library
// Which Lite glow a GlowText draws, by stroke weight.
//
//   halo  four copies of the glyphs, outlined, offset diagonally by 1 px at
//         20 %: a soft 2 px glow around a solid shape (█ ▀ ▄ ● ▲ ■).
//   soft  the same four copies without the outline. On a 1 px stroke the
//         outline grows the stroke to 3 px and the copies stack it to a blob
//         (✕ reads as ■, ◌ as a fat ring), so thin glyphs and letters get
//         this instead: a faint fringe, strokes left as drawn.
//   none  no layer at all.
//
// "auto" picks halo when every visible character is solid, else soft.

// Filled shapes in the bar font. Everything else (letters, box drawing,
// rings, crosses, dots, arrows) is thin.
var SOLID_RANGES = [
  [0x2580, 0x259f]           // block elements █ ▀ ▄ ▌ ▐ ░ ▒ ▓ ▖ ... ▟
]
var SOLID_CHARS = "■▪▬▮▰▲▴▶▸►▼▾◀◂◄◆●◖◗◢◣◤◥◼◾★⬛⬤♠♣♥♦⯅⯆⯇⯈"

var STYLES = ["auto", "halo", "soft"]

function isSolidChar(ch) {
  var code = ch.codePointAt(0)
  for (var i = 0; i < SOLID_RANGES.length; i++) {
    if (code >= SOLID_RANGES[i][0] && code <= SOLID_RANGES[i][1]) return true
  }
  return SOLID_CHARS.indexOf(ch) >= 0
}

// True when the text has something to draw and all of it is solid.
function isSolid(text) {
  var chars = Array.from(String(text === undefined || text === null ? "" : text)).filter(function(c) { return !/\s/.test(c) })
  if (chars.length === 0) return false
  for (var i = 0; i < chars.length; i++) if (!isSolidChar(chars[i])) return false
  return true
}

// The glow to draw for a style ("auto" | "halo" | "soft") and text.
function level(style, text) {
  if (!/\S/.test(String(text === undefined || text === null ? "" : text))) return "none"
  if (style === "halo" || style === "soft") return style
  return isSolid(text) ? "halo" : "soft"
}
