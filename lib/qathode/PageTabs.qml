pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons as Commons
import "nav.js" as Nav

// The page tabs under the glance: "1 NODES  2 COMPUTE  3 UPLINKS". The
// current page is phosphor with a 1 px underline; the rest inkDim. The host
// owns `current`: a click, an arrow or a number key emits picked(page) and
// the host sets current from it.
//   PageTabs { id: tabs; pages: ["nodes", "compute", "uplinks"]; labels: [...]
//              current: root.page; onPicked: function(p) { root.page = p } }
//   // in the panel's key handler:
//   onMoveRequested: function(dx, dy) { if (dx !== 0) tabs.handleMove(dx) ... }
//   onTextKey: function(t) { if (tabs.handleText(t)) return ... }
Row {
  id: root

  property var pages: []
  // Shown names, one per page; the page keys when empty.
  property var labels: []
  property string current: ""
  property bool numbered: true

  signal picked(string page)

  readonly property int count: (pages || []).length
  readonly property var numberKey: Nav.numbers(count)

  // The page an arrow (±1) or a number key ("1".."9") would pick, or "".
  function step(dir) { return Nav.step(pages, current, dir) }
  function forKey(text) { return Nav.forKey(pages, text) }

  // For a panel's key handler: picks and returns true when the key was a
  // page key.
  function handleMove(dx) {
    if (dx === 0 || count === 0) return false
    picked(step(dx > 0 ? 1 : -1))
    return true
  }
  function handleText(text) {
    var p = forKey(text)
    if (p === "") return false
    picked(p)
    return true
  }

  function tab(i) { return tabs.itemAt(i) }

  spacing: Commons.Style.spacing.xxl
  topPadding: Commons.Style.spacing.xs

  Repeater {
    id: tabs
    model: root.pages

    delegate: Item {
      id: tab
      required property string modelData
      required property int index
      readonly property bool isCurrent: root.current === modelData
      readonly property alias label: caption
      readonly property alias underline: line

      implicitWidth: caption.implicitWidth
      implicitHeight: caption.implicitHeight + Commons.Style.spacing.xs + 1

      Caps {
        id: caption
        text: (root.numbered ? (tab.index + 1) + " " : "")
          + (root.labels && root.labels.length > tab.index ? root.labels[tab.index] : tab.modelData)
        color: tab.isCurrent ? Phos.phosphor : Phos.inkDim
      }
      Rectangle {
        id: line
        visible: tab.isCurrent
        y: parent.height - 1
        width: caption.implicitWidth
        height: 1
        color: Phos.phosphor
      }
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.picked(tab.modelData)
      }
    }
  }
}
