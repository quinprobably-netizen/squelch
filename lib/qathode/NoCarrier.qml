import QtQuick
import qs.Commons as Commons
import "crt.js" as Crt

// A plugin's backend is down (SPEC.md "Effects"): NO CARRIER in block
// letters over faint static, one plain sentence saying what is wrong, and
// one button that fixes it. The static runs for staticMs (2 s) each time the
// view is shown, then holds still. Enter or a click emits fix().
//   NoCarrier { message: "qeep agent isn't running."; actionText: "Start it"; onFix: ... }
Item {
  id: root

  property string message: ""
  property string actionText: ""
  property bool actionEnabled: true
  property bool live: true
  property int staticMs: Crt.STATIC_MS

  signal fix()

  // Static frames drawn so far; it stops at staticMs.
  property int frame: 0
  readonly property int frameCount: Math.max(1, Math.ceil(staticMs / Crt.STATIC_FRAME_MS))
  readonly property bool staticRunning: live && visible && frame < frameCount && !Commons.Style.reduceMotion

  function trigger() {
    if (actionEnabled && actionText.length > 0) fix()
  }

  function restartStatic() {
    frame = 0
    noise.requestPaint()
  }

  implicitWidth: Math.max(head.implicitWidth, sentence.implicitWidth, button.implicitWidth) + 2 * Commons.Style.spacing.xxl
  implicitHeight: column.implicitHeight + 2 * Commons.Style.spacing.xxl

  activeFocusOnTab: true
  Keys.onReturnPressed: trigger()
  Keys.onEnterPressed: trigger()

  onVisibleChanged: if (visible) restartStatic()
  onLiveChanged: if (live) restartStatic()

  Timer {
    interval: Crt.STATIC_FRAME_MS
    repeat: true
    running: root.staticRunning
    onTriggered: {
      root.frame += 1
      noise.requestPaint()
    }
  }

  // Drawn at half resolution and scaled up unsmoothed: 2 px grains, and a
  // quarter of the buffer a full-size canvas would hold.
  Canvas {
    id: noise
    width: Math.ceil(root.width / 2)
    height: Math.ceil(root.height / 2)
    scale: 2
    transformOrigin: Item.TopLeft
    smooth: false
    opacity: 0.07
    onPaint: {
      var ctx = getContext("2d")
      ctx.clearRect(0, 0, width, height)
      ctx.fillStyle = Phos.ink
      var w = Math.floor(width), h = Math.floor(height)
      var dots = Crt.noise(root.frame + 1, w, h, Math.round(Crt.dotCount(w, h) * 0.6))
      for (var i = 0; i < dots.length; i += 2) ctx.fillRect(dots[i], dots[i + 1], 1, 1)
    }
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
  }

  Column {
    id: column
    x: Commons.Style.spacing.xxl
    y: Commons.Style.spacing.xxl
    spacing: Commons.Style.spacing.lg

    BlockText {
      id: head
      text: "NO CARRIER"
      alarm: true
    }

    Text {
      id: sentence
      text: root.message
      visible: text.length > 0
      textFormat: Text.PlainText
      color: Phos.inkDim
      font.family: Commons.Style.font.family
      font.pixelSize: Commons.Style.font.body
      wrapMode: Text.Wrap
      width: Math.min(implicitWidth, Math.max(head.implicitWidth, root.width - 2 * Commons.Style.spacing.xxl))
    }

    ActionButton {
      id: button
      visible: root.actionText.length > 0
      text: root.actionText
      actionEnabled: root.actionEnabled
      focused: root.activeFocus
      onClicked: root.trigger()
    }
  }
}
