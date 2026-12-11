import QtQuick
import qs.Commons as Commons
import "glyphs.js" as Glyphs

// A headline in the 3-row block font (SPEC.md "Type"): three rows of
// █ ▀ ▄ per character in the bar's mono font at its native size, one space
// column between characters. phosphor with Lite glow, or fault when alarm.
Item {
  id: root

  property string text: ""
  property bool alarm: false
  property bool glow: Phos.glowEnabled
  property int pixelSize: Commons.Style.font.body

  readonly property var rendered: Glyphs.render(text)
  readonly property var rows: rendered.rows
  readonly property var missing: rendered.missing
  readonly property int columns: rendered.columns
  readonly property color color: alarm ? Phos.fault : Phos.phosphor

  implicitWidth: label.implicitWidth
  implicitHeight: label.implicitHeight

  GlowText {
    id: label
    text: root.rows.join("\n")
    color: root.color
    glow: root.glow
    font.pixelSize: root.pixelSize
    lineHeightMode: Text.ProportionalHeight
    lineHeight: 1.0
    wrapMode: Text.NoWrap
  }
}
