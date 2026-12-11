import QtQuick
import qs.Commons as Commons
import "../lib/qathode"

// A one-line text field in the Phosphor look: a square track-coloured box
// (phosphor while it has the keys), the text in ink, the placeholder in
// inkDim. Built on TextInput, so the panel loads no QtQuick.Controls.
// `password` hides what is typed and keeps it out of the clipboard.
// A FocusScope: forceActiveFocus() on the field gives its input the keys.
//   Field { password: true; placeholder: "Passphrase"; onAccepted: ... }
FocusScope {
  id: field

  property bool password: false
  property string placeholder: ""
  property int maximumLength: 32767
  property alias text: input.text
  property alias validator: input.validator
  property alias inputMethodHints: input.inputMethodHints
  readonly property int echoMode: input.echoMode
  readonly property alias input: input
  readonly property bool editing: input.activeFocus

  signal accepted()
  signal escaped()

  function takeKeys() { input.forceActiveFocus() }

  implicitWidth: Commons.Style.space(160)
  implicitHeight: input.implicitHeight + 2 * Commons.Style.spacing.sm

  Rectangle {
    anchors.fill: parent
    color: Phos.deep
    border.width: 1
    border.color: field.editing ? Phos.phosphor : Phos.track
  }

  Txt {
    visible: input.text.length === 0
    x: input.x
    anchors.verticalCenter: parent.verticalCenter
    width: input.width
    text: field.placeholder
    color: Phos.inkDim
  }

  TextInput {
    id: input
    focus: true
    x: Commons.Style.spacing.md
    width: field.width - 2 * Commons.Style.spacing.md
    anchors.verticalCenter: parent.verticalCenter
    clip: true
    color: Phos.ink
    selectionColor: Phos.track
    selectedTextColor: Phos.ink
    font.family: Commons.Style.font.family
    font.pixelSize: Commons.Style.font.body
    echoMode: field.password ? TextInput.Password : TextInput.Normal
    passwordCharacter: "•"
    persistentSelection: false
    maximumLength: field.maximumLength
    onAccepted: field.accepted()
    Keys.onEscapePressed: function(event) {
      event.accepted = true
      field.escaped()
    }
  }

  MouseArea {
    anchors.fill: parent
    cursorShape: Qt.IBeamCursor
    onPressed: function(mouse) {
      input.forceActiveFocus()
      mouse.accepted = false
    }
  }
}
