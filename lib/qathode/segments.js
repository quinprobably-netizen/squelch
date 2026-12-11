.pragma library
// Segment maths for the s2 value strip and the s4 working sweep.

var MIN_SEGMENTS = 4
var MAX_SEGMENTS = 6
var DEFAULT_SEGMENTS = 5
var MIN_WIDTH = 24          // px, the whole strip
var STEP_MS = 100           // sweep: one segment per step
var PULSE_MS = 1400         // fault pulse period
var PULSE_MIN = 0.35        // fault pulse trough opacity
var TAIL = [1, 0.55, 0.25]  // sweep head, then its two-step tail

function clampSegments(n) {
  var v = Math.round(Number(n))
  if (!isFinite(v)) return DEFAULT_SEGMENTS
  return Math.max(MIN_SEGMENTS, Math.min(MAX_SEGMENTS, v))
}

// How many of n segments a 0..1 value lights. Anything above zero lights
// at least one, so a small non-zero value never reads as empty.
function litCount(value, n) {
  var v = Number(value)
  if (!isFinite(v) || v <= 0) return 0
  if (v >= 1) return n
  return Math.max(1, Math.min(n, Math.round(v * n)))
}

// Steps in one sweep cycle: the head crosses all n segments, then the strip
// rests dark for as many steps (the mockup's 1.2 s for 6 segments).
function sweepPeriod(n) {
  return 2 * n
}

// Brightness of segment i (0 = unlit track, 1 = full phosphor) at a step.
function sweepLevel(step, i, n) {
  var period = sweepPeriod(n)
  var head = ((Math.floor(step) % period) + period) % period
  var d = head - i
  return (d >= 0 && d < TAIL.length) ? TAIL[d] : 0
}

function stripWidth(width) {
  return Math.max(MIN_WIDTH, Number(width) || 0)
}

function segmentWidth(width, n, gap) {
  return (stripWidth(width) - gap * (n - 1)) / n
}

// 3 px tall with 2 px gaps at the bar's 12 px font; both double at 24 px.
function segmentHeight(fontPx) {
  return Math.max(2, Math.round(fontPx / 4))
}

function segmentGap(fontPx) {
  return Math.max(2, Math.round(fontPx / 6))
}
