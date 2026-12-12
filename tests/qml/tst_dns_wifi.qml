// Instantiates the real Panel.qml on the DNS and Wi-Fi views against stubbed
// shell imports: verifies DnsView (choices, leave confirm, pin/pinAll, TLS
// mismatch InfoRow, Admin launch) and WifiView (scan-if-stale, Forget arming
// and 400 ms guard on card & list, passphrase masking and stdin-only delivery).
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

  TestCase {
    name: "dnsAndWifi"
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

    function findPasswordField() {
      var list = walk(hub, function(n) {
        return n.visible && n.password === true && n.echoMode === TextInput.Password
      })
      return list.length > 0 ? list[0] : null
    }

    function finishAction(code, payload) {
      tryVerify(function() { return Harness.activeAction() !== null })
      var p = Harness.activeAction()
      var info = { command: p.command.slice(), writes: p.writes.slice() }
      p.complete(code === undefined ? 0 : code, payload === undefined ? "{\"ok\":true}" : payload)
      return info
    }

    function initTestCase() {
      tryVerify(function() { return Harness.watchProc() !== null })
    }

    function init() {
      Harness.clearLogs()
      hub.close()
      Harness.pushFixture(fixtureUrl("healthy"))
      hub.open()
      tryVerify(function() { return hub.loadedContent !== null })
    }

    // No test leaves a running action or a pending "Forgetting" to the next.
    function cleanup() {
      for (var i = 0; i < 8; i++) {
        wait(50)  // a queued action starts a turn later
        if (Harness.activeAction() === null) break
        Harness.activeAction().complete(0, "{\"ok\":true}")
      }
      hub.setPending({ connectId: "", forgetUuid: "", disconnecting: false })
    }

    function openWifi() {
      hub.openView("wifi", false)
      finishAction(0, "{\"ok\":true}")
      hub.setPending({ scanUntilMs: 0 })  // or the Scan stop is still busy
      Harness.clearLogs()
    }

    // A saved nearby network that has a row below it.
    function savedIndex() {
      for (var i = 0; i < hub.netList.length - 1; i++) {
        if (hub.netList[i].known && hub.netList[i].uuid !== "") return i
      }
      return -1
    }

    function forgetRan() {
      var p = Harness.activeAction()
      return p !== null && p.command.indexOf("forget") >= 0
    }

    // Enter as the panel hears it, past the key's repeat gap.
    function pressEnter() {
      wait(100)
      findKeyCatcher().activateRequested()
    }

    function armSaved() {
      var i = savedIndex()
      verify(i >= 0, "a saved network with a row below it")
      hub.setCursor("net:" + i, 0)
      hub.deleteKey()
      compare(hub.armedUuid, hub.netList[i].uuid)
      hub.armedAt = Date.now() - 500
      return i
    }

    function test_forget_disarms_when_the_keyboard_moves_the_cursor() {
      openWifi()
      var i = armSaved()
      findKeyCatcher().moveRequested(0, 1)
      compare(hub.cursor.row, "net:" + (i + 1))
      compare(hub.armedUuid, "", "moving away disarms")
      pressEnter()
      verify(!forgetRan(), "Enter on another network must not forget the one left")
    }

    function test_forget_disarms_when_the_pointer_moves_the_cursor() {
      openWifi()
      var i = armSaved()
      hub.setCursor("net:" + i, 0)
      compare(hub.armedUuid, hub.netList[i].uuid, "still on its own row: stays armed")
      hub.setCursor("net:" + (i + 1), 0)
      compare(hub.armedUuid, "", "moving away disarms")
    }

    function test_enter_off_the_armed_row_activates_the_cursor_row() {
      openWifi()
      hub.setCursor("scan", 0)
      // Armed without the cursor on it, as when the list reorders under it.
      hub.armForgetUuid(hub.netList[savedIndex()].uuid)
      hub.armedAt = Date.now() - 500
      pressEnter()
      verify(!forgetRan(), "Enter off the armed row must not forget")
      compare(hub.armedUuid, "")
      // the row under the cursor was activated
      compare(finishAction().command, [hub.bin, "wifi", "scan"])
    }

    function test_enter_on_the_armed_row_still_forgets() {
      openWifi()
      var i = armSaved()
      var uuid = hub.netList[i].uuid
      pressEnter()
      compare(finishAction().command, [hub.bin, "wifi", "forget", uuid])
    }

    function test_card_right_click_then_enter_forgets_the_connection_in_use() {
      openWifi()
      hub.setCursor("scan", 0)
      var areas = walk(hub, function(n) {
        return n.visible && n.acceptedButtons === Qt.RightButton && n.hoverEnabled === true
      })
      compare(areas.length, 1, "the card's secondary-click area")
      areas[0].clicked(null)
      compare(hub.armedUuid, hub.view.link.uuid)
      compare(hub.cursor.row, "card", "the click takes the cursor to the card")
      hub.armedAt = Date.now() - 500
      pressEnter()
      compare(finishAction().command, [hub.bin, "wifi", "forget", hub.view.link.uuid])
    }

    // The card's buttons keep their words while a Forget is up, so a click
    // on one does what it says and drops the Forget; it never forgets.
    function test_card_button_click_while_armed_does_what_it_says() {
      openWifi()
      var row = hub.rows.filter(function(r) { return r.id === "card" })[0]
      var d = row.items.indexOf("disconnect")
      verify(d >= 0, "the card offers Disconnect")
      hub.setCursor("card", d)
      hub.deleteKey()
      compare(hub.armedUuid, hub.view.link.uuid)
      hub.armedAt = Date.now() - 500
      hub.clickStop("card", d)
      compare(hub.armedUuid, "", "the click drops the Forget")
      compare(finishAction().command, [hub.bin, "wifi", "down"], "and disconnects, as the button says")
    }

    // With the mouse, the card's Forget is confirmed where it was asked:
    // a second right-click on the card, past the 400 ms guard.
    function test_card_second_right_click_confirms_forget() {
      openWifi()
      var areas = walk(hub, function(n) {
        return n.visible && n.acceptedButtons === Qt.RightButton && n.hoverEnabled === true
      })
      compare(areas.length, 1, "the card's secondary-click area")
      areas[0].clicked(null)
      compare(hub.armedUuid, hub.view.link.uuid)
      areas[0].clicked(null)
      compare(Harness.activeAction(), null, "a second click within 400 ms does not forget")
      compare(hub.armedUuid, hub.view.link.uuid, "and keeps it asked")
      hub.armedAt = Date.now() - 500
      areas[0].clicked(null)
      compare(finishAction().command, [hub.bin, "wifi", "forget", hub.view.link.uuid])
    }

    function test_dns_view_choices_confirm_pin_tls_and_admin() {
      hub.openView("dns", false)
      compare(hub.page, "dns")
      compare(Harness.activeAction(), null, "opening DNS never scans")

      // Tapping already-active Pi-hole is a no-op.
      hub.tapTile("pihole")
      compare(hub.confirm.open, false)
      compare(Harness.activeAction(), null)

      // Tapping Automatic asks inline first, does not run yet.
      hub.tapTile("auto")
      compare(hub.confirm.open, true)
      compare(hub.confirm.kind, "leave")
      compare(Harness.activeAction(), null)

      // Canceling runs nothing.
      hub.confirmCancel()
      compare(hub.confirm.open, false)
      compare(Harness.activeAction(), null)

      // Confirming runs `squelch dns auto`.
      hub.tapTile("auto")
      hub.confirmReplace()
      var autoRun = finishAction(0, "{\"ok\":true}")
      compare(autoRun.command, [hub.bin, "dns", "auto"])
      // Reconcile pending.dns with a snapshot reporting automatic mode.
      Harness.pushFixture(fixtureUrl("healthy"), function(s) { s.dns.mode = "auto" })

      // Leaks: Pin one and Pin all spawn exact argv.
      Harness.pushFixture(fixtureUrl("leaks"))
      hub.pinOne(0)
      var oneRun = finishAction(0, "{\"ok\":true}")
      compare(oneRun.command, [hub.bin, "dns", "pin", "b7e1c0d4-6a52-4c39-8f10-3e9d2a4c5b66"])
      // Reconcile pending.pinUuid with a snapshot where that profile leak is gone,
      // then re-push full leaks so pinAll has two profiles to pin.
      Harness.pushFixture(fixtureUrl("healthy"))
      Harness.pushFixture(fixtureUrl("leaks"))
      hub.pinAll()
      var allRun = finishAction(0, "{\"ok\":true}")
      compare(allRun.command, [
        hub.bin, "dns", "pin",
        "b7e1c0d4-6a52-4c39-8f10-3e9d2a4c5b66",
        "0c3d9f12-88aa-4e77-b5d1-72f6e0a1c9d3"
      ])

      // TLS mismatch surfaces dedicated Certificate InfoRow in DnsView.
      Harness.pushFixture(fixtureUrl("fallback"), function(s) {
        s.pihole.tlsMismatch = true
      })
      var texts = allVisibleTexts(hub)
      verify(texts.indexOf("Certificate") >= 0, "DnsView renders Certificate row: " + JSON.stringify(texts))
      verify(texts.indexOf("certificate changed") >= 0, "DnsView renders certificate changed value")

      // Admin opens via Quickshell.execDetached and closes panel.
      hub.openAdmin()
      compare(hub.opened, false)
      compare(Harness.detached.length, 1)
      compare(Harness.detached[0][0], "omarchy-launch-browser")
    }

    function test_wifi_view_scan_forget_and_passphrase_stdin_only() {
      hub.openView("wifi", false)
      compare(hub.page, "wifi")

      // Entering Wi-Fi runs `wifi scan --if-stale 60`.
      var scanRun = finishAction(0, "{\"ok\":true}")
      compare(scanRun.command, [hub.bin, "wifi", "scan", "--if-stale", "60"])

      // Nearby list renders known saved network and unknown secured network.
      var texts = allVisibleTexts(hub)
      verify(texts.indexOf("Home-Guest") >= 0)
      verify(texts.indexOf("Neighbor-5G") >= 0)
      verify(texts.indexOf("Saved") >= 0)

      // Forget on ConnectionCard: Delete arms, immediate repeat or <400ms does NOT confirm.
      hub.setCursor("card", 0)
      hub.deleteKey()
      compare(hub.armedUuid, "4a0f7e58-2d3c-4b8e-9c61-0d5a1f7e9b21")
      hub.keyAutoRepeat = true
      hub.deleteKey()
      compare(Harness.activeAction(), null, "auto-repeat must not confirm Forget")
      hub.keyAutoRepeat = false
      hub.deleteKey()
      compare(Harness.activeAction(), null, "press within 400 ms must not confirm Forget")

      // After >400 ms, second Delete confirms and spawns `wifi forget <uuid>`.
      hub.armedAt = Date.now() - 500
      hub.deleteKey()
      var forgetRun = finishAction(0, "{\"ok\":true}")
      compare(forgetRun.command, [hub.bin, "wifi", "forget", "4a0f7e58-2d3c-4b8e-9c61-0d5a1f7e9b21"])
      compare(hub.armedUuid, "")

      // Passphrase row for unknown secured network (Neighbor-5G).
      var targetIdx = -1
      for (var i = 0; i < hub.netList.length; i++) {
        if (hub.netList[i].ssid === "Neighbor-5G") { targetIdx = i; break }
      }
      verify(targetIdx >= 0, "Neighbor-5G in netList")
      hub.activateNet(targetIdx)
      compare(hub.passwordFor, "/org/freedesktop/NetworkManager/AccessPoint/30")
      var kc = findKeyCatcher()
      verify(kc.blocked, "PanelKeyCatcher blocked while passphrase row is open")

      var field = findPasswordField()
      verify(field !== null, "masked password TextField instantiated")
      compare(field.echoMode, TextInput.Password)

      // Esc closes and clears the passphrase field.
      field.text = "aborted-secret"
      hub.handleEscape()
      compare(hub.passwordFor, "")
      compare(field.text, "", "passphrase cleared on cancel")
      compare(Harness.activeAction(), null)

      // Re-open, enter passphrase, submit: cleared in same breath, stdin ONLY, never in argv.
      hub.activateNet(targetIdx)
      field = findPasswordField()
      verify(field !== null)
      field.text = "hunter2-secret"
      hub.submitPassword(field)
      compare(field.text, "", "field cleared immediately on submit")
      compare(hub.passwordFor, "")
      var connRun = finishAction(0, "{\"ok\":true}")
      compare(connRun.command, [hub.bin, "wifi", "connect", "/org/freedesktop/NetworkManager/AccessPoint/30"])
      verify(connRun.command.join(" ").indexOf("hunter2-secret") < 0, "passphrase never in argv")
      compare(connRun.writes, ["hunter2-secret\n"], "passphrase delivered exclusively on stdin")
    }
  }
}
