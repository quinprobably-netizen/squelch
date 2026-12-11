pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons as Commons
import "nav.js" as Nav

// The glance a panel opens on (SPEC.md "Glance first"): the block headline,
// "checked 3 s ago" and a still strip at its right, then at most three
// attention rows, worst first (fault, warn, note), the last one saying
// "+N more", or one calm sentence when there are none.
//   Glance {
//     headline: "4/5 UP"; alarm: level === "fault"
//     checked: "checked 3 s ago"
//     alerts: [{ level: "warn", text: "pi blocking paused", host: "loquat" }, ...]
//     stripValue: 0.8; stripState: barLevel; working: refreshing
//     onAlertClicked: function(a) { openHost(a.host) }
//   }
// Each alert needs level and text; anything else rides along to
// alertClicked. barLevel is the bar's state for these alerts: notes never
// colour the bar.
Column {
  id: root

  property string headline: ""
  property bool alarm: false
  property string checked: ""
  property var alerts: []
  property string calmText: ""
  property string moreText: "+%1 more"
  property bool showStrip: true
  property real stripValue: 0
  property string stripState: ""
  property bool working: false
  property int segments: 5
  property bool live: true

  signal alertClicked(var alert)

  readonly property var attention: Nav.attention(alerts, Nav.MAX_ATTENTION)
  readonly property var rows: attention.rows
  readonly property int more: attention.more
  readonly property string barLevel: Nav.barLevel(alerts)

  readonly property alias headlineItem: head
  readonly property alias checkedItem: checkedLabel
  readonly property alias stripItem: strip
  readonly property alias calmItem: calm

  function rowItem(i) { return rowRepeater.itemAt(i) }

  spacing: Commons.Style.spacing.sm

  Item {
    width: root.width
    implicitHeight: Math.max(head.implicitHeight, side.implicitHeight)

    BlockText {
      id: head
      text: root.headline
      alarm: root.alarm
    }

    Column {
      id: side
      anchors.right: parent.right
      anchors.verticalCenter: head.verticalCenter
      spacing: Commons.Style.spacing.sm

      Caps {
        id: checkedLabel
        anchors.right: parent.right
        visible: text.length > 0
        text: root.checked
      }
      SegmentStrip {
        id: strip
        anchors.right: parent.right
        visible: root.showStrip
        width: Commons.Style.space(40)
        segments: root.segments
        value: root.stripValue
        state: root.stripState
        working: root.working
        live: root.live
      }
    }
  }

  Repeater {
    id: rowRepeater
    model: root.rows
    delegate: AlertRow {
      required property var modelData
      required property int index
      width: root.width
      level: modelData.level || "note"
      text: modelData.text || ""
      more: index === root.rows.length - 1 ? root.more : 0
      moreText: root.moreText
      onClicked: root.alertClicked(modelData)
    }
  }

  Txt {
    id: calm
    visible: root.rows.length === 0
    width: root.width
    text: root.calmText
    color: Phos.inkDim
  }
}
