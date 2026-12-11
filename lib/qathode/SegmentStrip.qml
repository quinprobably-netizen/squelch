import QtQuick
import qs.Commons as Commons
import "segments.js" as Seg

// The s2 segmented value strip for bar widgets, with the s4 working sweep
// (SPEC.md "Bar widgets").
//   segments  4..6 (clamped)           value  0..1, lit = round(value × segments)
//   state     "ok" | "warn" | "fault"  (the Item's own state; "" reads as ok)
//   working   true runs the stepping sweep instead of the value
//   live      false stops all motion (bind it to the panel or bar being shown)
// Idle-silent: nothing runs unless it is sweeping or a fault is pulsing, and
// neither runs while hidden, not live, or under Commons.Style.reduceMotion.
Item {
  id: root

  property int segments: Seg.DEFAULT_SEGMENTS
  property real value: 0
  property bool working: false
  property bool live: true
  property bool glow: Phos.glowEnabled
  // The sweep's head position; the timer advances it. Set it with live:
  // false to pose one frame of the sweep.
  property int step: 0

  readonly property int count: Seg.clampSegments(segments)
  readonly property int lit: Seg.litCount(value, count)
  readonly property bool fault: state === "fault"
  readonly property color litColor: fault ? Phos.fault : (state === "warn" ? Phos.warn : Phos.phosphor)
  readonly property bool sweeping: working && live && visible && !Commons.Style.reduceMotion
  readonly property bool pulsing: fault && !working && lit > 0 && live && visible && !Commons.Style.reduceMotion
  readonly property bool animating: sweeping || pulsing
  property real pulseOpacity: 1

  readonly property int gap: Seg.segmentGap(Commons.Style.font.body)
  readonly property real segmentWidth: Seg.segmentWidth(width, count, gap)

  states: [
    State { name: "ok" },
    State { name: "warn" },
    State { name: "fault" }
  ]

  implicitWidth: Seg.MIN_WIDTH
  implicitHeight: Seg.segmentHeight(Commons.Style.font.body)

  onWorkingChanged: step = 0

  // Brightness of segment i: 1 lit, 0 unlit, between for the sweep's tail.
  // Under reduceMotion a working strip holds still at the first tail step.
  function level(i) {
    if (working) return Commons.Style.reduceMotion ? Seg.TAIL[1] : Seg.sweepLevel(step, i, count)
    return i < lit ? 1 : 0
  }

  Timer {
    interval: Seg.STEP_MS
    repeat: true
    running: root.sweeping
    onTriggered: root.step = (root.step + 1) % Seg.sweepPeriod(root.count)
  }

  SequentialAnimation on pulseOpacity {
    running: root.pulsing
    loops: Animation.Infinite
    NumberAnimation { to: Seg.PULSE_MIN; duration: Seg.PULSE_MS / 2; easing.type: Easing.InOutSine }
    NumberAnimation { to: 1; duration: Seg.PULSE_MS / 2; easing.type: Easing.InOutSine }
    onRunningChanged: if (!running) root.pulseOpacity = 1
  }

  Repeater {
    model: root.count
    delegate: Rectangle {
      id: seg
      required property int index
      readonly property real level: root.level(index)

      x: index * (root.segmentWidth + root.gap)
      width: root.segmentWidth
      height: root.height
      color: level >= 1 ? root.litColor : (level <= 0 ? Phos.track : Phos.mix(Phos.track, Phos.phosphor, level))
      opacity: (root.fault && !root.working && level >= 1) ? root.pulseOpacity : 1

      // Lite glow: a faint 1 px halo behind a lit segment.
      Rectangle {
        visible: root.glow && seg.level >= Seg.TAIL[1]
        z: -1
        x: -1
        y: -1
        width: seg.width + 2
        height: seg.height + 2
        color: Phos.glow(seg.level >= 1 ? root.litColor : Phos.phosphor)
      }
    }
  }
}
