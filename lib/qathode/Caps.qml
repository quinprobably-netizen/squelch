import QtQuick
import qs.Commons as Commons

// A Phosphor label (SPEC.md "Type"): caption size, small caps with wide
// spacing (0.12 em), in inkDim, one line, elided. Section heads, the glance's
// "checked 3 s ago", page tabs.
Text {
  textFormat: Text.PlainText
  color: Phos.inkDim
  font.family: Commons.Style.font.family
  font.pixelSize: Commons.Style.font.caption
  font.capitalization: Font.AllUppercase
  font.letterSpacing: Commons.Style.font.caption * 0.12
  elide: Text.ElideRight
  maximumLineCount: 1
}
