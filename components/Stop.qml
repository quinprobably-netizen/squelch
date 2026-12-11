import QtQuick
import qs.Commons as Commons
import "../lib/qathode"

// One stop of the panel's cursor: a row of Model.focusRows (or one item of
// it). The cursor shows as the surface fill and a › at the left edge; the
// content sits in a column after the caret's gutter. Hover moves the cursor
// here only when the pointer itself moved (hub.hoverCursor), and a click does
// what Enter does here (hub.clickStop).
//   Stop { hub: root.hub; row: "scan"; Txt { text: "Scan" } }
Item {
  id: stop

  required property var hub
  property string row: ""
  property int item: 0
  // Not a stop (a heading, a dead row): no cursor, no click.
  property bool live: true
  readonly property bool current: live && hub.has(row, item)
  readonly property int gutter: Commons.Style.space(10)
  default property alias content: column.data
  // A right click (the Wi-Fi rows arm Forget with it).
  signal rightClicked()
  readonly property alias column: column

  implicitWidth: gutter + column.implicitWidth
  implicitHeight: column.implicitHeight + 2 * Commons.Style.spacing.xs

  onCurrentChanged: if (current && !hub.cursorPointer) hub.ensureCursorVisible(stop)

  Rectangle {
    anchors.fill: parent
    visible: stop.current
    color: Phos.surface
  }

  GlowText {
    visible: stop.current
    x: 0
    y: Commons.Style.spacing.xs
    text: "›"
    color: Phos.phosphor
  }

  Column {
    id: column
    x: stop.gutter
    y: Commons.Style.spacing.xs
    width: stop.width - stop.gutter
    spacing: Commons.Style.spacing.xs
  }

  MouseArea {
    anchors.fill: parent
    z: -1
    enabled: stop.live
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    cursorShape: Qt.PointingHandCursor
    onPositionChanged: function(mouse) { stop.hub.hoverCursor(stop, mouse, stop.row, stop.item) }
    onClicked: function(mouse) {
      if (mouse.button === Qt.RightButton) stop.rightClicked()
      else stop.hub.clickStop(stop.row, stop.item)
    }
  }
}
