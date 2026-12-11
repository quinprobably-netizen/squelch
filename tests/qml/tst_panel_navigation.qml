// Instantiates the real Panel.qml against the stubbed shell imports and
// checks the Phosphor panel's frame: the glance (block headline, attention
// rows that open their page), the 380 px card, pages by ←→, digits, the
// route's jacks and IPC, the keyboard cursor that starts hidden, Esc, NO
// CARRIER and its one fix, the TLS mismatch on the route page, and that the
// content is built only on the first open and only the page that is up exists.
import QtQuick
import QtTest
import Harness
import qs.Commons
import "../.." as Squelch

Item {
  id: stage
  width: 600
  height: 920

  Squelch.Panel { id: hub }
  // Never opened: the panel's content must not exist.
  Squelch.Panel { id: idle }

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

    // The hub's own card (Harness.card is whichever panel was made last).
    function card() {
      var list = walk(hub, function(n) { return typeof n.shown === "number" })
      return list.length > 0 ? list[0] : null
    }

    function byName(name) {
      var list = walk(hub, function(n) { return n.objectName === name })
      return list.length > 0 ? list[0] : null
    }

    function allVisibleTexts(rootItem) {
      return walk(rootItem, function(n) {
        return n.visible && typeof n.text === "string" && n.text !== "" && n.textFormat !== undefined
      }).map(function(n) { return n.text })
    }

    function findKeyCatcher(panel) {
      var list = walk(panel, function(n) { return typeof n.blocked === "boolean" && typeof n.textKey === "function" })
      return list.length > 0 ? list[0] : null
    }

    function findIpc() {
      var list = hub.data || []
      for (var i = 0; i < list.length; i++) {
        if (list[i] && list[i].target === "qqq.squelch" && typeof list[i].view === "function") return list[i]
      }
      return null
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
      tryVerify(function() { return hub.loadedContent !== null })
    }

    function test_glance_first_on_a_380_card_built_on_first_open() {
      compare(hub.page, "route")
      verify(!hub.cursorActive, "the cursor starts hidden")
      var glance = byName("squelchGlance")
      verify(glance !== null, "the glance")
      compare(glance.headline, "PI .153")
      compare(glance.alarm, false)
      compare(glance.alerts.length, 0, "healthy: all quiet")
      verify(card().width <= 380 + 1 && card().width >= 360, "the 380 px card: " + card().width)
      // the key line fits its line
      var keys = walk(hub, function(n) { return typeof n.fits === "boolean" && typeof n.capacity === "number" })
      compare(keys.length, 1)
      verify(keys[0].fits, "the key line fits: " + keys[0].text)
      // only the page that is up exists
      compare(walk(hub, function(n) { return n.objectName === "squelchPassphrase" }).length, 0, "no Wi-Fi page while on the route")
      // a panel never opened has built nothing
      compare(idle.opened, false)
      compare(walk(idle, function(n) { return n.objectName === "squelchKeys" }).length, 0, "nothing built before the first open")
    }

    function test_the_glance_says_what_needs_attention_and_opens_its_page() {
      Harness.pushFixture(fixtureUrl("watchdog-rest"))
      var glance = byName("squelchGlance")
      verify(glance.rows.length >= 1)
      compare(glance.rows[0].level, "fault", "the threat comes first")
      glance.alertClicked(glance.rows[0])
      compare(hub.page, "watchdog")
      Harness.pushFixture(fixtureUrl("bypassed"))
      compare(byName("squelchGlance").alarm, true, "a bypass is the alarm colour")
    }

    function test_pages_by_arrows_digits_route_jacks_and_ipc() {
      var kc = findKeyCatcher(hub)
      verify(kc !== null, "PanelKeyCatcher instantiated")
      // ←→ step through the pages
      kc.moveRequested(1, 0)
      compare(hub.page, "wifi")
      compare(hub.cursorActive, false, "a new page shows no cursor")
      tryVerify(function() { return Harness.activeAction() !== null })
      Harness.activeAction().complete(0, "{\"ok\":true}")
      kc.moveRequested(1, 0)
      compare(hub.page, "dns")
      kc.moveRequested(1, 0)
      compare(hub.page, "route", "no watchdog: after DNS the pages wrap round to the route (the kit's PageTabs)")
      kc.moveRequested(-1, 0)
      compare(hub.page, "dns")
      kc.moveRequested(1, 0)
      compare(hub.page, "route")

      // the first ↓ shows the cursor on the first jack; the next walks along
      kc.moveRequested(0, 1)
      compare(hub.cursorActive, true)
      compare(hub.cursorPointer, false)
      compare(hub.cursor.row, "route")
      compare(hub.cursor.item, 0)
      kc.moveRequested(0, 1)
      compare(hub.cursor.item, 1, "↓ walks along the route's jacks")
      wait(100) // a press within 80 ms of the last one is a held key's repeat
      kc.activateRequested()
      compare(hub.page, "dns", "the Pi-hole's jack opens DNS without a watchdog")

      // digits, refused for a page that is not there
      kc.textKey("1", 0)
      compare(hub.page, "route")
      kc.textKey("4", 0)
      compare(hub.page, "route", "no watchdog page in this state")
      var ipc = findIpc()
      verify(ipc !== null)
      ipc.view("watchdog")
      compare(hub.page, "route", "IPC refuses the watchdog page when there is none")
      kc.textKey("3", 0)
      compare(hub.page, "dns")
      kc.textKey("\b", 0)
      compare(hub.page, "route", "Backspace goes back to the route")

      // a pointer on a jack opens its page with no cursor
      hub.openRouteNode("ap")
      compare(hub.page, "wifi")
      compare(hub.cursorActive, false)
      tryVerify(function() { return Harness.activeAction() !== null })
      Harness.activeAction().complete(0, "{\"ok\":true}")

      // with a watchdog the Pi-hole's jack, 4 and IPC open it
      Harness.pushFixture(fixtureUrl("watchdog-rest"))
      hub.openRouteNode("ph")
      compare(hub.page, "watchdog")
      kc.textKey("1", 0)
      kc.textKey("4", 0)
      compare(hub.page, "watchdog")
      ipc.view("main")
      compare(hub.page, "route", "main is the route's old name")
      ipc.view("watchdog")
      compare(hub.page, "watchdog")

      // Esc closes from any page (no drill-down to step out of)
      hub.handleEscape()
      compare(hub.opened, false)
    }

    function test_every_opening_starts_on_its_first_page() {
      hub.setPage("dns", false)
      hub.close()
      hub.open()
      compare(hub.page, "route")
      Harness.pushFixture(fixtureUrl("offline"))
      hub.close()
      hub.open()
      compare(hub.page, "wifi", "no link: the networks to join")
    }

    function test_no_carrier_says_one_sentence_and_offers_one_fix() {
      Squelch.SquelchService.down = true
      var nc = byName("squelchNoCarrier")
      verify(nc !== null && nc.visible, "NO CARRIER replaces the panel")
      verify(!byName("squelchGlance").parent.visible, "the glance and pages are hidden")
      var kc = findKeyCatcher(hub)
      kc.activateRequested()
      // the fix starts the watcher now
      tryVerify(function() { return Harness.watchProc() !== null })
      Squelch.SquelchService.down = false
      verify(!nc.visible)
    }

    function test_tls_mismatch_shows_on_the_route_even_while_unreachable_or_failed_over() {
      Harness.pushFixture(fixtureUrl("unreachable"), function(s) { s.pihole.tlsMismatch = true })
      compare(hub.hero.kind, "unreachable")
      compare(hub.hero.apiIssue, "tls")
      var texts = allVisibleTexts(hub)
      verify(texts.some(function(t) { return t.indexOf("certificate changed") >= 0 }), JSON.stringify(texts))
      Harness.pushFixture(fixtureUrl("fallback"), function(s) { s.pihole.tlsMismatch = true })
      compare(hub.hero.kind, "fallback")
      texts = allVisibleTexts(hub)
      verify(texts.some(function(t) { return t.indexOf("certificate changed") >= 0 }), JSON.stringify(texts))
    }
  }
}
