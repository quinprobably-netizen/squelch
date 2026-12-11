import QtQuick
import qs.Commons as Commons
import qs.Ui as Ui

// A plugin's bar widget (SPEC.md "Bar widgets"): the shell's own
// WidgetButton for the label, tooltip and clicks, with the s2 segmented
// strip under the label.
//   BarStrip {
//     bar: root.bar
//     text: "󰒋 4/5"
//     strip: ({ value: 0.8, state: "warn", working: false, alarm: false })
//     tooltipText: "4 of 5 up"
//     onPressed: function(button) { ... }
//   }
// strip.value 0–1 lights segments; strip.state ("" | "warn" | "fault")
// colours them, and a fault pulses; strip.working runs the s4 sweep;
// strip.alarm turns the label fault red. lit turns it phosphor (something
// is busy). Missing fields read as calm. Idle, it animates nothing.
Item {
  id: root

  property var bar: null
  property string text: ""
  property string tooltipText: ""
  property bool dimmed: false
  property bool lit: false
  property var strip: ({ value: 0, state: "", working: false, alarm: false })
  property int segments: 5
  // Motion switch for the strip (fault pulse, sweep), on while shown.
  property bool live: true

  signal pressed(int button)
  signal wheelMoved(int delta)

  readonly property alias button: widget
  readonly property alias segmentStrip: segments
  readonly property bool alarm: !!(strip && strip.alarm)

  implicitWidth: widget.implicitWidth
  implicitHeight: widget.implicitHeight

  Ui.WidgetButton {
    id: widget
    anchors.fill: parent
    bar: root.bar
    horizontalMargin: 6
    text: root.text
    active: root.alarm || root.lit
    activeColor: root.alarm ? Phos.fault : Phos.phosphor
    dimmed: root.dimmed
    tooltipText: root.tooltipText
    onPressed: function(mouseButton) { root.pressed(mouseButton) }
    onWheelMoved: function(delta) { root.wheelMoved(delta) }
  }

  SegmentStrip {
    id: segments
    anchors.horizontalCenter: parent.horizontalCenter
    y: parent.height - height - Commons.Style.spacing.xs
    width: Math.max(24, widget.labelWidth)
    segments: root.segments
    value: root.strip && root.strip.value !== undefined ? Number(root.strip.value) || 0 : 0
    state: root.strip && root.strip.state ? String(root.strip.state) : ""
    working: !!(root.strip && root.strip.working)
    live: root.live
  }
}
