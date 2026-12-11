import QtQuick
import qs.Commons as Commons
import "crt.js" as Crt

// CRT power-on for a panel's content (SPEC.md "Effects"): when `active`
// turns true the content appears as a bright horizontal line and opens to
// full height in about 180 ms. It plays once per opening and never repeats
// while the panel stays open. Under Commons.Style.reduceMotion it shows the content
// at once. A Scale transform and one flash rectangle: no layer, no shader.
//   PowerOn { anchors.fill: parent; active: panel.open; ...content... }
Item {
  id: root

  property bool active: false
  // 0..1 through the power-on; 1 is plain content. The animation drives
  // it; set it with active false to pose one frame.
  property real progress: 1
  readonly property bool running: anim.running
  readonly property var frame: Crt.frame(progress)
  // The line is at least 2 px tall, so it shows on a short panel too.
  readonly property real yScale: frame.yScale >= 1 ? 1 : Math.max(frame.yScale, height > 0 ? 2 / height : 1)
  default property alias content: stage.data

  signal finished()

  function play() {
    if (Commons.Style.reduceMotion) {
      anim.stop()
      progress = 1
      finished()
      return
    }
    anim.restart()
  }

  onActiveChanged: {
    if (active) play()
    else anim.stop()
  }
  Component.onCompleted: if (active) play()
  onVisibleChanged: if (!visible && anim.running) {
    anim.stop()
    progress = 1
  }

  NumberAnimation {
    id: anim
    target: root
    property: "progress"
    from: 0
    to: 1
    duration: Crt.POWER_ON_MS
    easing.type: Easing.Linear
    onFinished: root.finished()
  }

  Item {
    id: stage
    width: root.width
    height: root.height
    transform: Scale {
      origin.x: stage.width / 2
      origin.y: stage.height / 2
      yScale: root.yScale
    }
  }

  // The flash rides the same transform, so at the start it is the line.
  Rectangle {
    visible: root.frame.flash > 0
    width: root.width
    height: root.height
    color: Phos.mix(Phos.phosphor, Phos.ink, 0.5)
    opacity: root.frame.flash
    transform: Scale {
      origin.x: root.width / 2
      origin.y: root.height / 2
      yScale: root.yScale
    }
  }
}
