import QtQuick
import qs.Commons as Commons

// What a detail page shows for something that is down or stale: why, in one
// plain sentence (up to three lines), the command that checks it, and one
// action. Lighter than NO CARRIER, which is for the whole backend.
//   OfflineCard { message: "Ryzen hasn't answered for 4 min."
//                 command: "$ ssh milfbox"; actionText: "Check now"
//                 onAct: root.refresh("ryzen") }
Column {
  id: root

  property string message: ""
  property string command: ""
  property string actionText: ""
  property string actionKey: "enter"
  property bool actionEnabled: true
  property bool focused: false

  signal act()

  readonly property alias messageItem: why
  readonly property alias commandItem: cmd
  readonly property alias button: button

  spacing: Commons.Style.spacing.sm
  topPadding: Commons.Style.spacing.sm
  bottomPadding: Commons.Style.spacing.sm

  Txt {
    id: why
    width: root.width
    wrapMode: Text.Wrap
    maximumLineCount: 3
    text: root.message
    visible: text.length > 0
  }
  Txt {
    id: cmd
    width: root.width
    text: root.command
    color: Phos.inkDim
    visible: text.length > 0
  }
  ActionButton {
    id: button
    visible: root.actionText.length > 0
    text: root.actionText
    key: root.actionKey
    actionEnabled: root.actionEnabled
    focused: root.focused
    onClicked: root.act()
  }
}
