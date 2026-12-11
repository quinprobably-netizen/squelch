// Multi-monitor Squelch: two real Panel.qml instances (one per monitor)
// verifying ShellIpc focused-monitor and already-open routing (`ipcCopy()`).
import QtQuick
import QtTest
import Harness
import Quickshell.Hyprland
import qs.Commons
import "../.." as Squelch

Item {
  id: stage
  width: 600
  height: 920

  QtObject {
    id: fakeBar
    property color foreground: "#ffffff"
    property color urgent: "#ff5555"
    property string fontFamily: "monospace"
    function moduleWidgets(name) {
      return name === "qqq.squelch" ? [mon1, mon2] : []
    }
  }

  Squelch.Panel { id: mon1; bar: fakeBar; testScreenName: "DP-1" }
  Squelch.Panel { id: mon2; bar: fakeBar; testScreenName: "HDMI-A-1" }

  TestCase {
    name: "panelMultimonitorIpc"
    when: windowShown

    function fixtureUrl(name) {
      return Qt.resolvedUrl("../fixtures/" + name + ".json")
    }

    function initTestCase() {
      tryVerify(function() { return Harness.watchProc() !== null })
    }

    function init() {
      Style.reduceMotion = true
      Harness.clearLogs()
      mon1.close()
      mon2.close()
      Hyprland.focusedMonitor = null
      Harness.pushFixture(fixtureUrl("watchdog-rest"))
    }

    function test_toggle_open_close_route_to_focused_and_open_monitor() {
      verify(!mon1.opened && !mon2.opened)

      // Monitor 2 is focused: calling monitor 1's ShellIpc (the first live
      // handler in multi-monitor bars) toggles monitor 2 open, not monitor 1.
      Hyprland.focusedMonitor = { name: "HDMI-A-1" }
      mon1.ipc.toggle()
      verify(!mon1.opened, "unfocused monitor 1 must stay closed")
      verify(mon2.opened, "focused monitor 2 must open")

      // Even if Hyprland focus moves to monitor 1 while monitor 2 is open,
      // IPC routes to the already-open monitor 2 for view/toggle/close.
      Hyprland.focusedMonitor = { name: "DP-1" }
      mon1.ipc.view("dns")
      verify(!mon1.opened)
      verify(mon2.opened)
      compare(mon2.page, "dns")

      mon1.ipc.view("watchdog")
      compare(mon2.page, "watchdog")
      compare(mon1.page, "route", "main is the route page's old name")

      mon1.ipc.toggle()
      verify(!mon1.opened && !mon2.opened, "toggle closes the already-open monitor 2")

      // With both closed and monitor 1 focused, open/view/hide act on monitor 1.
      mon1.ipc.open()
      verify(mon1.opened)
      verify(!mon2.opened)
      mon1.ipc.view("dns")
      compare(mon1.page, "dns")
      mon1.ipc.hide()
      verify(!mon1.opened && !mon2.opened)

      // With monitor 2 focused, show/close act on monitor 2.
      Hyprland.focusedMonitor = { name: "HDMI-A-1" }
      mon1.ipc.show()
      verify(!mon1.opened)
      verify(mon2.opened)
      mon1.ipc.close()
      verify(!mon1.opened && !mon2.opened)
    }
  }
}
