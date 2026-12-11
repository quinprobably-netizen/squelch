import QtQuick
import qs.Commons as Commons

// A plain-word action: [ Check now ] in phosphor, the key that fires it
// beside it in inkDim. A click, or Enter while it has focus, emits clicked().
// It glows (soft, so the letters stay crisp) while focused, hovered or set
// `focused` by a panel that keeps its own cursor.
// Not called Button: the shell's qs.Ui has a Button, and with both imported
// the later import silently wins.
//   ActionButton { text: "Start soundhub.service"; onClicked: ... }
Row {
  id: root

  property string text: ""
  property string key: "enter"
  property bool actionEnabled: true
  property bool focused: false

  signal clicked()

  readonly property alias labelItem: label
  readonly property alias keyItem: keyText
  readonly property bool lit: focused || activeFocus || area.containsMouse

  function trigger() {
    if (actionEnabled && text.length > 0) clicked()
  }

  spacing: Commons.Style.spacing.md
  opacity: actionEnabled ? 1 : 0.45

  Keys.onReturnPressed: trigger()
  Keys.onEnterPressed: trigger()

  GlowText {
    id: label
    text: "[ " + root.text + " ]"
    color: Phos.phosphor
    glow: Phos.glowEnabled && root.lit

    MouseArea {
      id: area
      anchors.fill: parent
      enabled: root.actionEnabled
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: root.trigger()
    }
  }

  Txt {
    id: keyText
    visible: root.key.length > 0
    anchors.verticalCenter: label.verticalCenter
    text: root.key
    color: Phos.inkDim
  }
}
