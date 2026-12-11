import QtQuick
import qs.Commons as Commons

// Stand-in for the shell's Ui/WidgetButton.qml, offscreen: the members a
// bar widget uses (label, active colour, dimming, tooltip text, presses),
// with the shell's geometry at base size 12. bar may be null.
Item {
  id: root

  property var bar: null
  property string text: ""
  property string fontFamily: Commons.Style.font.family
  property real fontSize: Commons.Style.font.body
  property color foreground: Commons.Color.foreground
  property color activeColor: Commons.Color.urgent
  property bool active: false
  property real horizontalMargin: 8.5
  property real verticalPadding: 6
  property bool dimmed: false
  property bool interactive: true
  property string tooltipText: ""

  signal pressed(int button)
  signal wheelMoved(int delta)

  readonly property bool vertical: !!(bar && bar.vertical === true)
  readonly property real labelWidth: label.visible ? label.implicitWidth : 0
  readonly property alias label: label

  visible: text !== ""
  opacity: dimmed ? 0.45 : 1
  implicitWidth: Math.max(12, label.implicitWidth + horizontalMargin * 2)
  implicitHeight: 26

  Text {
    id: label
    anchors.centerIn: parent
    text: root.text
    textFormat: Text.PlainText
    color: root.active ? root.activeColor : root.foreground
    font.family: root.fontFamily
    font.pixelSize: root.fontSize
  }

  MouseArea {
    anchors.fill: parent
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    enabled: root.interactive
    onClicked: function(mouse) { root.pressed(mouse.button) }
    onWheel: function(wheel) { root.wheelMoved(wheel.angleDelta.y) }
  }
}
