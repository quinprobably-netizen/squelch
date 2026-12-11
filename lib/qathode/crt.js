.pragma library
// CRT power-on timing and NO CARRIER static.

var POWER_ON_MS = 180
var LINE = 0.006          // yScale of the bright horizontal line
var HOLD = 0.25           // progress spent as a line
var OPEN = 0.6            // progress at which it reaches full height
var STATIC_MS = 2000      // NO CARRIER static runs this long, then stops
var STATIC_FRAME_MS = 80
var DOT_AREA = 14         // one static dot per this many square px

function clamp01(p) {
  var v = Number(p)
  if (!isFinite(v)) return 0
  return Math.max(0, Math.min(1, v))
}

// The power-on at progress p (0..1): the content's vertical scale and the
// strength of the bright flash over it.
function frame(p) {
  var t = clamp01(p)
  var yScale = 1
  if (t <= HOLD) yScale = LINE
  else if (t < OPEN) {
    var u = (t - HOLD) / (OPEN - HOLD)
    yScale = LINE + (1 - LINE) * (1 - Math.pow(1 - u, 3))
  }
  // The flash falls off fast once the line starts to open, like the
  // mockup's brightness(6) -> 1.6 -> 1.
  var flash = t <= HOLD ? 1 : Math.pow(1 - (t - HOLD) / (1 - HOLD), 2)
  return { yScale: yScale, flash: Math.max(0, Math.min(1, flash)) }
}

function dotCount(w, h) {
  return Math.max(0, Math.floor((w * h) / DOT_AREA))
}

// count dots as a flat [x0, y0, x1, y1, ...] list, repeatable for a seed
// (mulberry32), so shots of the static are stable.
function noise(seed, w, h, count) {
  var a = (seed | 0) + 0x6d2b79f5
  function next() {
    a = (a + 0x6d2b79f5) | 0
    var t = Math.imul(a ^ (a >>> 15), 1 | a)
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
  var out = []
  for (var i = 0; i < count; i++) {
    out.push(Math.floor(next() * w))
    out.push(Math.floor(next() * h))
  }
  return out
}
