// Resident memory of the panel, offscreen; run through tools/memory:
//   qml6 -I imports Mem.qml -- <fixture.json> <mode> [ui.json]
// mode: "bare" (the same window and imports, no plugin), "closed" (the bar
// widget and its service, panel shut) or "open" (the panel open, on the
// ui.json page if one is given). 2.6 s after the case is up (after the CRT
// power-on and any static), VmRSS is printed as `MEM rss_kb=N` and the
// process exits.
import QtQuick
import QtQuick.Window
import Harness
import "../.." as Plugin

Window {
  id: win
  width: 480
  height: 900
  visible: true
  color: "black"

  readonly property string mode: Harness.outPath
  readonly property var panel: loader.item
  property bool measuring: false

  Loader {
    id: loader
    active: win.mode !== "bare" && Plugin.SquelchService.haveState
    source: Qt.resolvedUrl("../../Panel.qml")
  }

  function rssKb() {
    var x = new XMLHttpRequest()
    x.open("GET", "file:///proc/self/status", false)
    x.send()
    var m = /VmRSS:\s+(\d+)/.exec(x.responseText)
    return m ? m[1] : "0"
  }

  function begin() {
    if (measuring) return
    measuring = true
    after.start()
  }

  onFrameSwapped: {
    if (measuring) return
    if (mode === "bare") { begin(); return }
    if (!panel) { update(); return }
    if (mode === "closed") { begin(); return }
    if (!panel.opened) { panel.open(); update(); return }
    var ui = Harness.ui
    if (typeof ui.view === "string" && ui.view !== "main" && panel.page !== ui.view) panel.openView(ui.view, false)
    begin()
  }

  Timer {
    id: after
    interval: 2600
    onTriggered: { console.log("MEM rss_kb=" + win.rssKb()); Qt.exit(0) }
  }
  Timer { interval: 20000; running: true; onTriggered: { console.warn("mem: timed out"); Qt.exit(1) } }
}
