import QtQuick
import qs.Commons as Commons

// One readout row: the label on the left in inkDim, the value right-aligned
// in ink (or valueColor), and with meter: true a still s2 strip at the right
// edge. A meter is a reading, not motion: it never pulses or sweeps.
//   Kv { label: "memory"; value: "3.1 / 7.6 GiB"; meter: true; fraction: 0.41 }
// Width defaults to the parent's. The label takes at most 45 % of it; a long
// value elides in the middle.
Item {
  id: row

  property string label: ""
  property string value: ""
  property color valueColor: Phos.ink
  property bool meter: false
  property real fraction: 0
  property string meterState: ""
  property int segments: 6
  property real meterWidth: Commons.Style.space(36)

  readonly property alias labelItem: key
  readonly property alias valueItem: val
  readonly property alias meterItem: strip

  width: parent ? parent.width : 0
  implicitHeight: Math.max(key.implicitHeight, val.implicitHeight)

  Txt {
    id: key
    anchors.left: parent.left
    anchors.verticalCenter: parent.verticalCenter
    width: Math.min(implicitWidth, row.width * 0.45)
    text: row.label
    color: Phos.inkDim
  }

  SegmentStrip {
    id: strip
    visible: row.meter
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    width: row.meterWidth
    segments: row.segments
    value: row.fraction
    state: row.meterState
    live: false
  }

  Txt {
    id: val
    anchors.left: key.right
    anchors.leftMargin: Commons.Style.spacing.lg
    anchors.right: row.meter ? strip.left : parent.right
    anchors.rightMargin: row.meter ? Commons.Style.spacing.lg : 0
    anchors.verticalCenter: parent.verticalCenter
    horizontalAlignment: Text.AlignRight
    elide: Text.ElideMiddle
    text: row.value
    color: row.valueColor
  }
}
