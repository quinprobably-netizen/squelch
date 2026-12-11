.pragma library
// The Phosphor block font: three rows of █ ▀ ▄ per character, drawn as text
// in the mono font with one space column between characters. The map is the
// approved one from mockups/r5.html. Add letters here as plugins need them.

var GLYPHS = {
  "0": ["█▀█", "█ █", "▀▀▀"],
  "1": ["▀█ ", " █ ", "▀▀▀"],
  "2": ["▀▀█", "█▀▀", "▀▀▀"],
  "3": ["▀▀█", " ▀█", "▀▀▀"],
  "4": ["█ █", "▀▀█", "  ▀"],
  "5": ["█▀▀", "▀▀█", "▀▀▀"],
  "6": ["█▀▀", "█▀█", "▀▀▀"],
  "7": ["▀▀█", "  █", "  ▀"],
  "8": ["█▀█", "█▀█", "▀▀▀"],
  "9": ["█▀█", "▀▀█", "▀▀▀"],
  "/": ["  █", " █ ", "▀  "],
  ".": ["   ", "   ", " ▀ "],
  " ": [" ", " ", " "],
  "A": ["█▀█", "█▀█", "▀ ▀"],
  "C": ["█▀▀", "█  ", "▀▀▀"],
  "E": ["█▀▀", "█▀▀", "▀▀▀"],
  "I": ["▀█▀", " █ ", "▀▀▀"],
  "K": ["█ █", "██ ", "▀ ▀"],
  "N": ["█▀█", "█ █", "▀ ▀"],
  "O": ["█▀█", "█ █", "▀▀▀"],
  "P": ["█▀█", "█▀▀", "▀  "],
  "R": ["█▀█", "█▀▄", "▀ ▀"],
  "S": ["█▀▀", "▀▀█", "▀▀▀"],
  "T": ["▀█▀", " █ ", " ▀ "],
  "U": ["█ █", "█ █", "▀▀▀"]
}

function has(c) {
  return Object.prototype.hasOwnProperty.call(GLYPHS, c)
}

// { rows: [3 strings], columns: width in character cells, missing: [chars
// with no glyph, drawn blank as a space] }. Lower case draws as upper case.
function render(text) {
  var s = (text === null || text === undefined) ? "" : String(text).toUpperCase()
  var rows = ["", "", ""]
  var missing = []
  var chars = Array.from(s)
  for (var i = 0; i < chars.length; i++) {
    var c = chars[i]
    var g = GLYPHS[c]
    if (!has(c)) {
      if (missing.indexOf(c) < 0) missing.push(c)
      g = GLYPHS[" "]
    }
    for (var r = 0; r < 3; r++) rows[r] += (i > 0 ? " " : "") + g[r]
  }
  return { rows: rows, columns: rows[0].length, missing: missing }
}

function rowsText(text) {
  return render(text).rows.join("\n")
}
