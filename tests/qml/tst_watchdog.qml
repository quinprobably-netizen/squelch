// Instantiates the real Panel.qml on the Watchdog view against stubbed shell
// imports: verifies card width (520 vs 488), PatchBay 488 width, WatchdogView
// visual order, single active ticket, held jack order, action queueing & busy
// disabling, label field focus/Esc/commit/failure/say() escaping, PinFooter
// masking & stdin-only delivery, and Esc step order.
import QtQuick
import QtTest
import Harness
import qs.Commons
import "../.." as Squelch

Item {
  id: stage
  width: 600
  height: 980

  Squelch.Panel { id: hub }

  TestCase {
    name: "watchdogView"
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

    function findKeyCatcher() {
      var list = walk(hub, function(n) { return typeof n.blocked === "boolean" && typeof n.textKey === "function" })
      return list.length > 0 ? list[0] : null
    }

    function findKeyboardPanel() {
      var list = walk(hub, function(n) { return typeof n.fittedContentWidth === "function" })
      return list.length > 0 ? list[0] : null
    }

    function findPatchBay() {
      var list = walk(hub, function(n) { return n.railW !== undefined && n.bayW !== undefined })
      return list.length > 0 ? list[0] : null
    }

    function findLabelInput() {
      var list = walk(hub, function(n) {
        return n.visible && typeof n.sent === "string" && typeof n.commit === "function" && typeof n.sync === "function"
      })
      return list.length > 0 ? list[0] : null
    }

    function findPinInput() {
      var list = walk(hub, function(n) {
        return n.visible && n.echoMode === TextInput.Password && n.maximumLength === 4
      })
      return list.length > 0 ? list[0] : null
    }

    function findTicketButtons() {
      return walk(hub, function(n) {
        return n.visible && typeof n.kind === "string" && typeof n.padX === "number" && n.hub === hub && n.height === Style.space(27)
      })
    }

    function finishAction(code, payload) {
      tryVerify(function() { return Harness.activeAction() !== null })
      var p = Harness.activeAction()
      var info = { command: p.command.slice(), writes: p.writes.slice() }
      p.complete(code === undefined ? 0 : code, payload === undefined ? "{\"ok\":true}" : payload)
      return info
    }

    function waitSettleIdle() {
      tryVerify(function() { return !hub.wdBusy }, 3000)
    }

    function initTestCase() {
      tryVerify(function() { return Harness.watchProc() !== null })
    }

    function init() {
      Harness.clearLogs()
      hub.close()
      Harness.pushFixture(fixtureUrl("watchdog-rest"))
      hub.open()
      tryVerify(function() { return hub.cardOpaque })
      hub.openView("watchdog", false)
      compare(hub.page, "watchdog")
    }

    function cleanup() {
      var guard = 0
      while (Harness.activeAction() !== null && guard++ < 10) {
        Harness.activeAction().complete(1, "{\"ok\":false}")
      }
      hub.wdQueue = []
      hub.close()
    }

    function test_card_width_board_size_and_held_order() {
      var kp = findKeyboardPanel()
      verify(kp !== null, "KeyboardPanel instantiated")
      compare(kp.contentWidth, 520, "watchdog card is 520 wide")

      var bay = findPatchBay()
      verify(bay !== null, "PatchBay instantiated")
      compare(bay.railW, 70)
      compare(bay.bayW, 418)
      compare(bay.implicitWidth, 488, "PatchBay is 70 + 418 = 488")

      // WatchdogView children sit in strict top-to-bottom order once laid out.
      var wdCol = bay.parent
      verify(wdCol !== null && wdCol.children.length >= 9, "WatchdogView column exists")
      tryVerify(function() { return bay.y > 0 })
      var prevY = -1
      for (var ci = 0; ci < wdCol.children.length; ci++) {
        var ch = wdCol.children[ci]
        if (!ch.visible || ch.height <= 0) continue
        verify(ch.y >= prevY, "WatchdogView child " + ci + " sits at or below previous visible child")
        prevY = ch.y
      }

      // Leaving watchdog restores 488 card width while keeping wdOrder across views.
      var initialOrder = hub.wdOrder.slice()
      verify(initialOrder.length === 8)
      hub.goBack(false)
      compare(kp.contentWidth, 488, "main card is 488 wide")
      compare(hub.wdOrder, initialOrder, "wdOrder stays held across views")

      // Closing the panel clears wdOrder.
      hub.close()
      compare(hub.wdOrder.length, 0, "wdOrder cleared on panel close")
    }

    function test_tickets_paging_flip_and_escape_order() {
      // Opening device ticket activates only DeviceTicket; opening alert switches to AlertTicket.
      hub.wdToggleDevice("02:00:00:00:00:28")
      compare(hub.wdTicket.kind, "device")
      compare(hub.wdTicketMac, "02:00:00:00:00:28")
      verify(findLabelInput() !== null, "DeviceTicket instantiated with label field")

      hub.wdOpenAlert(1)
      compare(hub.wdTicket.kind, "alert")
      compare(findLabelInput(), null, "only one ticket active at a time")

      // Esc step order: PIN -> flip confirm -> ticket -> back to main -> close.
      hub.wdFlip = true
      hub.wdOpenPin()
      compare(hub.wdPinOpen, true)

      hub.handleEscape()
      compare(hub.wdPinOpen, false, "Esc 1 closes PIN")
      compare(hub.wdFlip, true)

      hub.handleEscape()
      compare(hub.wdFlip, false, "Esc 2 closes flip confirm")
      verify(hub.wdTicket !== null)

      hub.handleEscape()
      compare(hub.wdTicket, null, "Esc 3 closes open ticket")
      compare(hub.page, "watchdog")

      hub.handleEscape()
      compare(hub.page, "main", "Esc 4 leaves watchdog to main")
      compare(hub.opened, true)

      hub.handleEscape()
      compare(hub.opened, false, "Esc 5 closes panel")

      // Paging with 30 devices (watchdog-n30).
      Harness.pushFixture(fixtureUrl("watchdog-n30"))
      hub.open()
      hub.openView("watchdog", false)
      compare(hub.wdScroll, 0)
      hub.wdPage(1)
      compare(hub.wdScroll, 1)
      hub.wdPage(-1)
      compare(hub.wdScroll, 0)

      // Flipping NORMAL: BLOCKED -> ADS PASS asks first; ADS PASS -> BLOCKED runs at once.
      hub.wdPressKey()
      compare(hub.wdFlip, true)
      compare(Harness.activeAction(), null)
      hub.wdConfirmFlip()
      var flipOn = finishAction(0, "{\"ok\":true}")
      compare(flipOn.command, [hub.bin, "watchdog", "exempt-default", "on"])
      waitSettleIdle()

      Harness.pushFixture(fixtureUrl("watchdog-mode"))
      hub.wdPressKey()
      compare(hub.wdFlip, false)
      var flipOff = finishAction(0, "{\"ok\":true}")
      compare(flipOff.command, [hub.bin, "watchdog", "exempt-default", "off"])
      waitSettleIdle()
    }

    function test_action_serialization_busy_disabling_and_watch_refresh() {
      hub.wdToggleDevice("02:00:00:00:00:28")
      Harness.clearLogs()

      // Start a gate action, queue a patch while running: one runs at a time.
      hub.wdGate("02:00:00:00:00:28", 300)
      compare(hub.wdBusy, true)
      var btns = findTicketButtons()
      verify(btns.length > 1, "TicketButtons found")
      var disabledCount = 0
      var closeEnabled = false
      for (var i = 0; i < btns.length; i++) {
        if (btns[i].text === hub.strings.t("wd.act.close")) {
          compare(btns[i].enabled, true, "Close stays enabled while wdBusy")
          closeEnabled = true
        } else {
          compare(btns[i].enabled, false, "Action TicketButton '" + btns[i].text + "' disabled while wdBusy")
          disabledCount++
        }
      }
      verify(disabledCount > 0, "at least one action TicketButton disabled")
      verify(closeEnabled, "Close button found and enabled")

      // Living room TV already has a cord to ADS PASS; patching to blocked queues behind gate.
      hub.wdPatch("02:00:00:00:00:28", "blocked")
      compare(hub.wdQueue.length, 1, "second action waits in FIFO queue")

      var first = finishAction(0, "{\"ok\":true}")
      compare(first.command, [hub.bin, "watchdog", "gate", "02:00:00:00:00:28", "300"])
      verify(Harness.watchWrites.indexOf("devices\n") >= 0, "successful watchdog action tells watcher to re-read devices")

      // After settle timer expires, queued patch runs automatically.
      var second = finishAction(0, "{\"ok\":true}")
      compare(second.command, [hub.bin, "watchdog", "patch", "02:00:00:00:00:28", "blocked"])
      waitSettleIdle()
    }

    function test_label_field_focus_escape_commit_failure_and_say_escaping() {
      // say() preserves replacement metacharacters literally.
      compare(hub.say({ key: "wd.ticket.line", args: ["$& $1 %2"] }), "LINE $& $1 %2")

      var kc = findKeyCatcher()
      hub.wdToggleDevice("02:00:00:00:00:28")
      var field = findLabelInput()
      verify(field !== null)
      compare(field.text, "Living room TV")
      compare(field.sent, "Living room TV")

      // Focus blocks PanelKeyCatcher; unchanged text sends nothing on blur.
      field.forceActiveFocus()
      tryVerify(function() { return field.activeFocus })
      compare(hub.wdLabelFocus, true)
      compare(hub.wdEditing, true)
      compare(kc.blocked, true)

      // Escape reverts to `sent` and sends nothing.
      field.text = "Unsaved Draft"
      keyClick(Qt.Key_Escape)
      compare(field.text, "Living room TV")
      compare(Harness.activeAction(), null)

      // Edit and close ticket via wdSetTicket(null): commits once and releases focus.
      field.forceActiveFocus()
      tryVerify(function() { return field.activeFocus })
      field.text = "Den TV"
      hub.wdSetTicket(null)
      compare(hub.wdLabelFocus, false)
      compare(hub.wdEditing, false)
      var lblOk = finishAction(0, "{\"ok\":true}")
      compare(lblOk.command, [hub.bin, "watchdog", "label", "02:00:00:00:00:28", "Den TV"])
      waitSettleIdle()

      // Failed label emits wdLabelFailed and restores the jack's real name.
      hub.wdToggleDevice("02:00:00:00:00:28")
      field = findLabelInput()
      verify(field !== null)
      field.forceActiveFocus()
      tryVerify(function() { return field.activeFocus })
      field.text = "Bad Label"
      field.accepted()
      var lblFail = finishAction(1, "{\"ok\":false,\"error\":\"api\",\"detail\":\"down\"}")
      compare(lblFail.command, [hub.bin, "watchdog", "label", "02:00:00:00:00:28", "Bad Label"])
      compare(field.text, "Living room TV", "failed label restores jack name")
      compare(field.sent, "Living room TV")
    }

    function test_pin_footer_masking_validation_and_stdin_only_secret() {
      var kc = findKeyCatcher()
      hub.wdOpenPin()
      compare(hub.wdPinOpen, true)

      var pinField = findPinInput()
      verify(pinField !== null, "PinFooter TextInput instantiated")
      compare(pinField.echoMode, TextInput.Password)
      compare(pinField.maximumLength, 4)
      verify((pinField.inputMethodHints & Qt.ImhDigitsOnly) !== 0, "digits only hint set")

      pinField.forceActiveFocus()
      tryVerify(function() { return pinField.activeFocus })
      compare(hub.wdPinFocus, true)
      compare(kc.blocked, true)

      // Short PIN refused inline without spawning any process; field cleared.
      pinField.text = "12"
      hub.wdSubmitPin(pinField)
      compare(pinField.text, "", "field cleared on invalid submit")
      compare(Harness.activeAction(), null, "invalid PIN spawns nothing")
      verify(hub.wdPinNote !== "", "inline validation note shown")

      // Valid 4-digit PIN: cleared immediately, no digits in argv, delivered ONLY via stdin.
      pinField.text = "1234"
      hub.wdSubmitPin(pinField)
      compare(pinField.text, "", "PIN field cleared in same breath")
      var pinRun = finishAction(0, "{\"ok\":true}")
      compare(pinRun.command, [hub.bin, "watchdog", "pin", "set"])
      verify(pinRun.command.join(" ").indexOf("1234") < 0, "PIN digits never in argv")
      compare(pinRun.writes, ["1234\n"], "PIN delivered exclusively via stdin")
      compare(hub.wdPinOpen, false, "PinFooter closes on ok")
      waitSettleIdle()
    }
  }
}
