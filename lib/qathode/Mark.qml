import QtQuick
import "marks.js" as Marks

// A status mark by tone (marks.js):
//   ok ●  warn ▲  fault ▲  down ✕  stale ◌  off ○  none ○  note ·
// Lit tones (ok, warn, fault, down, stale) glow; off, none and note do not.
// GlowText's auto style gives ● ▲ the halo and keeps ✕ ◌ crisp.
GlowText {
  property string tone: "ok"
  readonly property bool lit: Marks.lit(tone)

  text: Marks.glyph(tone)
  color: Phos[Marks.role(tone)]
  glow: Phos.glowEnabled && lit
}
