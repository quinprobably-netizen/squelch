.pragma library
// Status marks by tone: glyph, colour role (a Phos property), and whether
// the mark is lit. A lit mark glows (SPEC.md "Glow means signal").
//   ok ●  warn ▲  fault ▲  down ✕  stale ◌  off ○  none ○  note ·

var TONES = ["ok", "warn", "fault", "down", "stale", "off", "none", "note"]

var MARKS = {
  ok: { glyph: "●", role: "ok", lit: true },
  warn: { glyph: "▲", role: "warn", lit: true },
  fault: { glyph: "▲", role: "fault", lit: true },
  down: { glyph: "✕", role: "fault", lit: true },
  stale: { glyph: "◌", role: "warn", lit: true },
  off: { glyph: "○", role: "inkDim", lit: false },
  none: { glyph: "○", role: "inkDim", lit: false },
  note: { glyph: "·", role: "inkDim", lit: false }
}

function mark(tone) {
  return MARKS[tone] || MARKS.off
}

function glyph(tone) { return mark(tone).glyph }
function role(tone) { return mark(tone).role }
function lit(tone) { return MARKS[tone] !== undefined && MARKS[tone].lit }
