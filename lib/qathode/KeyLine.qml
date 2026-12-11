import QtQuick
import qs.Commons as Commons
import "nav.js" as Nav

// The key line at every panel's foot (SPEC.md "Frames and layout"), always
// shown, at caption size in inkDim. `keys` is a list of [key, verb] pairs;
// build it from the standard vocabulary with pick():
//   KeyLine { id: keyLine; keys: keyLine.pick(["tab", "pages", "open", "check", "close"]) }
//   keys: keyLine.pick(["tab", "act", "close"], { act: "start" })   // rename a verb
// Standard keys (nav.js KEYS): tab panels · ←→ page · ↑↓ move (or scroll) ·
// ⏎ open (or act) · esc back, then close · r check; numbers(n) gives 1–n.
//
// Width: in the 380 px panel the line gets 326 px, about 53 caption
// characters (capacity). It stays on one line and elides at the right; with
// wrap: true it takes up to two lines, breaking only between pairs. `fits`
// is false when anything was cut.
Text {
  id: root

  readonly property var defaultKeys: Nav.DEFAULT_KEYS
  readonly property var standard: Nav.KEYS
  property var keys: defaultKeys
  property bool wrap: false

  // Caption columns that fit in the current width.
  readonly property real columnWidth: metrics.advanceWidth("0")
  readonly property int capacity: columnWidth > 0 ? Math.floor(width / columnWidth) : 0
  readonly property bool fits: !truncated

  function pick(names, verbs) { return Nav.keys(names, verbs) }

  text: Nav.keyText(keys)
  textFormat: Text.PlainText
  color: Phos.inkDim
  font.family: Commons.Style.font.family
  font.pixelSize: Commons.Style.font.caption
  wrapMode: wrap ? Text.Wrap : Text.NoWrap
  elide: Text.ElideRight
  maximumLineCount: wrap ? 2 : 1

  FontMetrics {
    id: metrics
    font: root.font
  }
}
