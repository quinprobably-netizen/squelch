import QtQuick
import qs.Commons as Commons
import "glow.js" as Glow

// Text with the Lite glow: four faint copies of the same glyphs behind it,
// offset diagonally by 1 px (extra text nodes, no shader, no layer). For
// headlines, status marks and the cursor only; body text never glows.
//
// glowStyle (glow.js): "auto" (default) draws the outlined halo behind solid
// glyphs (█ ▀ ▄ ● ▲ ■) and the soft glow, the copies without an outline,
// behind anything thin (✕ ◌ ○ · box drawing, letters), so a 1 px stroke is
// never smeared into a blob. "halo" or "soft" forces one.
Text {
  id: root

  property bool glow: Phos.glowEnabled
  property color glowColor: color
  property string glowStyle: "auto"
  // What is drawn: "halo", "soft" or "none".
  readonly property string glowLevel: glow ? Glow.level(glowStyle, text) : "none"

  textFormat: Text.PlainText
  font.family: Commons.Style.font.family
  font.pixelSize: Commons.Style.font.body

  Loader {
    active: root.glowLevel !== "none"
    width: root.width
    height: root.height
    z: -1
    sourceComponent: Item {
      // Four copies offset diagonally by spread px: overlapping near the
      // glyph and alone at the rim, they fall off like a soft glow.
      Repeater {
        model: 4
        delegate: Text {
          required property int index
          x: (index % 2 === 0 ? -1 : 1) * Phos.glowSpread
          y: (index < 2 ? -1 : 1) * Phos.glowSpread
          text: root.text
          textFormat: Text.PlainText
          font: root.font
          lineHeight: root.lineHeight
          lineHeightMode: root.lineHeightMode
          horizontalAlignment: root.horizontalAlignment
          verticalAlignment: root.verticalAlignment
          wrapMode: root.wrapMode
          elide: root.elide
          maximumLineCount: root.maximumLineCount
          width: root.width
          height: root.height
          color: Phos.glow(root.glowColor)
          style: root.glowLevel === "halo" ? Text.Outline : Text.Normal
          styleColor: Phos.glow(root.glowColor)
        }
      }
    }
  }
}
