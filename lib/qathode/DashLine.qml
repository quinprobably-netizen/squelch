pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons as Commons

// A 1 px line, solid, dashed or dotted, square-ended, in track by default.
// Links in a drawing: up solid, degraded dashed, down dotted.
//   DashLine { width: 120; pattern: "dashed"; color: Phos.warn }
//   DashLine { height: 40; vertical: true; pattern: "dotted" }
// Dashed is 6 on 4 off, dotted 2 on 4 off (Style.space px), or set dash
// and gap. A dash that would run past the end is left out.
Item {
  id: root

  property string pattern: "solid"
  property color color: Phos.track
  property bool vertical: false
  property int thickness: 1
  property int dash: pattern === "dotted" ? Commons.Style.space(2) : Commons.Style.space(6)
  property int gap: Commons.Style.space(4)

  readonly property bool solid: pattern !== "dashed" && pattern !== "dotted"
  readonly property real length: vertical ? height : width
  readonly property int dashCount: solid || dash <= 0 ? 0 : Math.max(0, Math.floor((length + gap) / (dash + gap)))

  implicitWidth: vertical ? thickness : 0
  implicitHeight: vertical ? 0 : thickness

  Rectangle {
    visible: root.solid
    width: root.vertical ? root.thickness : root.width
    height: root.vertical ? root.height : root.thickness
    color: root.color
  }

  Repeater {
    model: root.dashCount
    delegate: Rectangle {
      required property int index
      x: root.vertical ? 0 : index * (root.dash + root.gap)
      y: root.vertical ? index * (root.dash + root.gap) : 0
      width: root.vertical ? root.thickness : root.dash
      height: root.vertical ? root.dash : root.thickness
      color: root.color
    }
  }
}
