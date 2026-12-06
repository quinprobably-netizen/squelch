// Instantiates the real Panel.qml and standalone HeroViz.qml against the
// stubbed shell imports: verifies MainView visual order, HeroViz isolation and
// Style.reduceMotion gating, route pointer vs keyboard cursor navigation,
// ShellIpc view switching, watchdog gating, and TLS mismatch hero surfacing.
import QtQuick
import QtTest
import Harness
import qs.Commons
import "../.." as Squelch
import "../../components" as Components

Item {
  id: stage
  width: 600
  height: 920

  Squelch.Panel { id: hub }

  // Standalone HeroViz: proves it takes only `view` and `tr`, never `hub`.
  Components.HeroViz {
    id: standaloneViz
    width: 488
    view: hub.view
    nowS: hub.nowMs / 1000
    animate: true
    accent: hub.accent
    fg: hub.fg
    dim: hub.dim
    urgent: hub.urgent
    warning: hub.warning
    fontFamily: hub.fontFamily
    fontSize: hub.typeSmall
    tr: function(key) { return hub.strings.t(key) }
  }

  TestCase {
    name: "panelNavigation"
    when: windowShown

    function fixtureUrl(name) {
      return Qt.resolvedUrl("../fixtures/" + name + ".json")
    }

    function walk(node, pred, out) {
      var list = out || []
      if (!node) return list
      if (pred(node)) list.push(node)
      var kids = node.children || []
      for (var i = 0; i < kids.length; i++) walk(kids[i], pred, list)
      return list
    }

    function allVisibleTexts(rootItem) {
      return walk(rootItem, function(n) {
        return n.visible && typeof n.text === "string" && n.text !== "" && n.textFormat !== undefined
      }).map(function(n) { return n.text })
    }

    function findKeyCatcher() {
      var list = walk(hub, function(n) { return typeof n.blocked === "boolean" && typeof n.textKey === "function" })
      return list.length > 0 ? list[0] : null
    }

    function findIpc() {
      var list = hub.data || []
      for (var i = 0; i < list.length; i++) {
        if (list[i] && list[i].target === "qqq.squelch" && typeof list[i].view === "function") return list[i]
      }
      return null
    }

    function findMainColumn() {
      var list = walk(hub, function(n) {
        return n.children && n.children.length === 5 && n.spacing === 0 && n.hub === hub
      })
      return list.length > 0 ? list[0] : null
    }

    function initTestCase() {
      tryVerify(function() { return Harness.watchProc() !== null })
    }

    function init() {
      Style.reduceMotion = true
      Harness.clearLogs()
      hub.close()
      Harness.pushFixture(fixtureUrl("healthy"))
      hub.open()
      tryVerify(function() { return hub.cardOpaque })
    }

    function test_main_view_layout_and_standalone_heroviz() {
      compare(hub.page, "main")
      verify(!hub.cursorActive, "cursor starts hidden on open")

      // Real visual order inside MainView: Header, Hero, PauseTile, Hairline, IpFooter.
      var mainCol = findMainColumn()
      verify(mainCol !== null, "MainView column exists")
      compare(mainCol.children.length, 5)
      for (var i = 1; i < mainCol.children.length; i++) {
        verify(mainCol.children[i].y >= mainCol.children[i - 1].y,
               "MainView child " + i + " sits at or below child " + (i - 1))
      }

      // Standalone HeroViz properties and Style.reduceMotion gating.
      verify(standaloneViz.implicitHeight > 0, "HeroViz computes positive implicitHeight")
      verify(typeof standaloneViz.overlap === "number")
      verify(standaloneViz.legendColor !== undefined)
      compare(standaloneViz.flowing, false, "reduceMotion=true halts ambient flow")
      Style.reduceMotion = false
      compare(standaloneViz.flowing, true, "reduceMotion=false allows flow while animate=true")
      Style.reduceMotion = true
      compare(standaloneViz.flowing, false)

      // Leak count renders as a badge on the Pi-hole node in HeroViz.
      Harness.pushFixture(fixtureUrl("leaks"))
      var badgeTexts = allVisibleTexts(standaloneViz)
      verify(badgeTexts.indexOf("2") >= 0, "leak count badge 2 rendered on HeroViz: " + JSON.stringify(badgeTexts))
    }

    function test_pointer_vs_keyboard_navigation_and_watchdog_gate() {
      // Pointer click on AP node opens Wi-Fi view with no keyboard cursor.
      hub.openRouteNode("ap")
      compare(hub.page, "wifi")
      compare(hub.cursorActive, false, "pointer-opened view hides keyboard cursor")
      // Finish the auto scan-if-stale started on entering Wi-Fi.
      tryVerify(function() { return Harness.activeAction() !== null })
      Harness.activeAction().complete(0, "{\"ok\":true}")

      // Leaving with pointer hides cursor on main too.
      hub.goBack(true)
      compare(hub.page, "main")
      compare(hub.cursorActive, false, "pointer back hides cursor")

      // Keyboard move + activate opens view with keyboard cursor active and cursorPointer=false.
      var kc = findKeyCatcher()
      verify(kc !== null, "PanelKeyCatcher instantiated")
      kc.moveRequested(0, 0)
      compare(hub.cursorActive, true)
      compare(hub.cursorPointer, false)
      compare(hub.cursor.row, "route")
      hub.moveCursor(1, 0) // AP -> Pi-hole (without watchdog, opens dns)
      hub.activateCursor()
      compare(hub.page, "dns")
      compare(hub.cursorActive, true, "keyboard-opened view keeps cursor active")
      compare(hub.cursorPointer, false)

      // Esc steps back to main, then closes panel.
      hub.handleEscape()
      compare(hub.page, "main")
      compare(hub.opened, true)
      hub.handleEscape()
      compare(hub.opened, false)

      // Re-open: watchdog refused when absent from snapshot.
      hub.open()
      kc.textKey("3", 0)
      compare(hub.page, "main", "watchdog view refused without watchdog in state")
      var ipc = findIpc()
      verify(ipc !== null, "ShellIpc handler instantiated")
      ipc.view("watchdog")
      compare(hub.page, "main", "IPC refuses watchdog view when watchdog absent")

      // Keys 1 and 2 work through PanelKeyCatcher.
      kc.textKey("1", 0)
      compare(hub.page, "dns")
      kc.textKey("\b", 0)
      compare(hub.page, "main")

      // Once watchdog is present in snapshot, key 3, IPC, and Pi-hole route node open it.
      Harness.pushFixture(fixtureUrl("watchdog-rest"))
      hub.openRouteNode("ph")
      compare(hub.page, "watchdog")
      hub.goBack(false)
      compare(hub.page, "main")
      hub.openRouteNode("up")
      compare(hub.page, "dns")
      hub.goBack(false)
      ipc.view("watchdog")
      compare(hub.page, "watchdog")
      ipc.view("main")
      compare(hub.page, "main")
    }

    function test_tls_mismatch_surfaces_in_hero_even_during_unreachable_and_fallback() {
      Harness.pushFixture(fixtureUrl("unreachable"), function(s) {
        s.pihole.tlsMismatch = true
      })
      compare(hub.hero.kind, "unreachable")
      compare(hub.hero.apiIssue, "tls")
      var texts = allVisibleTexts(hub)
      verify(texts.some(function(t) { return t.indexOf("certificate changed") >= 0 }),
             "Hero renders certificate changed text while unreachable: " + JSON.stringify(texts))

      Harness.pushFixture(fixtureUrl("fallback"), function(s) {
        s.pihole.tlsMismatch = true
      })
      compare(hub.hero.kind, "fallback")
      compare(hub.hero.apiIssue, "tls")
      texts = allVisibleTexts(hub)
      verify(texts.some(function(t) { return t.indexOf("certificate changed") >= 0 }),
             "Hero renders certificate changed text while failed over: " + JSON.stringify(texts))
    }
  }
}
