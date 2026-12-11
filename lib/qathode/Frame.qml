import QtQuick
import qs.Commons as Commons

// A box-drawing style frame (┌─ TITLE ──┐ │ └──┘) drawn as 1 px QML lines
// in track, square corners. The title, if any, sits in a gap in the top
// line as a label: small caps, wide spacing, inkDim. Children go inside,
// inset by `padding`.
Item {
  id: root

  property string title: ""
  property color lineColor: Phos.track
  property color titleColor: Phos.inkDim
  property int padding: Commons.Style.spacing.xxl
  default property alias content: body.data
  readonly property alias contentItem: body

  readonly property bool hasTitle: title.length > 0
  // The top line runs through the middle of the title's line.
  readonly property real topY: hasTitle ? Math.round(label.y + label.height / 2) : 0
  readonly property real stub: Commons.Style.spacing.xxl

  // Sized from the children's implicit sizes, not childrenRect, so a child
  // that fills the frame's width does not loop back into it.
  function extent(horizontal) {
    var m = 0
    for (var i = 0; i < body.children.length; i++) {
      var c = body.children[i]
      m = Math.max(m, horizontal ? c.implicitWidth : c.implicitHeight)
    }
    return m
  }
  implicitWidth: Math.max(extent(true) + 2 * padding, hasTitle ? label.implicitWidth + 2 * stub + 2 : 0)
  implicitHeight: topY + extent(false) + 2 * padding

  // Top: a short stub, the title, then the rest.
  Rectangle {
    x: 0
    y: root.topY
    width: root.hasTitle ? label.x - Commons.Style.spacing.sm : root.width
    height: 1
    color: root.lineColor
  }
  Rectangle {
    visible: root.hasTitle
    x: label.x + label.width + Commons.Style.spacing.sm
    y: root.topY
    width: Math.max(0, root.width - x)
    height: 1
    color: root.lineColor
  }
  Rectangle { x: 0; y: root.topY; width: 1; height: root.height - root.topY; color: root.lineColor }
  Rectangle { x: root.width - 1; y: root.topY; width: 1; height: root.height - root.topY; color: root.lineColor }
  Rectangle { x: 0; y: root.height - 1; width: root.width; height: 1; color: root.lineColor }

  Text {
    id: label
    visible: root.hasTitle
    x: root.stub + Commons.Style.spacing.sm
    y: 0
    text: root.title
    textFormat: Text.PlainText
    color: root.titleColor
    font.family: Commons.Style.font.family
    font.pixelSize: Commons.Style.font.caption
    font.capitalization: Font.AllUppercase
    font.letterSpacing: Commons.Style.font.caption * 0.12
  }

  Item {
    id: body
    x: root.padding
    y: root.topY + root.padding
    width: Math.max(0, root.width - 2 * root.padding)
    height: Math.max(0, root.height - root.topY - 2 * root.padding)
  }
}
