import QtQuick
import "../lib/qathode"

// A plain-word action that is also a stop of the panel's cursor: lit while
// the cursor is on it, and a click does what Enter does there. The key beside
// it is its own letter when it has one, else ⏎ while the cursor is on it.
ActionButton {
  id: btn

  required property var hub
  property string row: ""
  property int item: 0
  property string letter: ""

  focused: hub.has(row, item)
  key: letter !== "" ? letter : (focused ? "⏎" : "")
  onClicked: hub.clickStop(row, item)
}
