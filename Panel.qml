pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.Ui
import qs.Commons as Commons
import "lib/qathode"
import "Model.js" as Model
import "components"
import "pages"

// squelch in Phosphor: the network panel for the bar, drawn as a switchboard.
// It replaces omarchy.network and tells the truth about DNS: the resolver
// that answers is read per link from systemd-resolved, and a Pi-hole's
// health, blocking and day of queries come from the `squelch` backend
// (backend/, installed as ~/.local/bin/squelch).
//
// Glance first: a block headline names the line DNS is patched to ("PI .153",
// "NOT PI", "NO NET"), the connection and its signal sit at its right, and at
// most three attention rows follow (Model.glanceAlerts). Then the pages, a
// key away: ROUTE (the switchboard: PC, the access point, the Pi-hole, the
// resolver beyond, each node a way into its page), WI-FI (the link in use
// and the networks nearby), DNS (the resolver chain, the choice of resolver,
// leaks, failover) and WATCHDOG (a qberrypi's devices and alerts, when the
// Pi-hole has one). A watchdog device or alert opens as a detail page. NO
// CARRIER replaces all of it when `squelch watch` is not answering.
//
// This file is the glue: the UI state (page, cursor, pending requests, inline
// notes) and the actions. What to show and what to run is decided in
// Model.js (pure, tested under tests/). The state comes from SquelchService,
// the single `squelch watch` child the whole shell shares; the bar makes one
// widget per monitor, and each reads that one service and tells it when its
// panel opens and closes. The panel's content is built the first time it
// opens (KeyboardPanel.content), and only the page that is up exists.
Panel {
  id: root
  moduleName: "qqq.squelch"
  ipcTarget: "qqq.squelch"
  // Own the IpcHandler (below), as the other plugin panels do.
  manageIpc: false

  readonly property string bin: SquelchService.bin

  Commons.Translations { id: tr; directory: Qt.resolvedUrl("i18n") }
  readonly property var strings: tr
  readonly property var glyphs: Model.GLYPH
  function t(key) { return tr.t(key) }

  function formatNumber(value, decimals) { return Commons.I18n.formatNumber(value, decimals) }
  function formatInt(n) { return Qt.locale(Commons.I18n.formatLocale).toString(n, "f", 0) }

  // A word the model names by key ({ key, args }, or lit() text), in the
  // catalog's words.
  function say(w) {
    if (!w) return ""
    if (!w.key) return w.text === undefined ? "" : String(w.text)
    return Model.sayWord(w, function(key) { return tr.t(key) })
  }

  // The colour of a model tone (Model's accent | dim | warning | urgent, and
  // the kit's own names).
  function toneColor(tone) {
    switch (tone) {
    case "accent": case "lit": return Phos.phosphor
    case "warning": case "warn": return Phos.warn
    case "urgent": case "fault": return Phos.fault
    case "ok": return Phos.ok
    case "dim": case "legend": return Phos.inkDim
    default: return Phos.ink
    }
  }

  // -------------------------------------------------------------- state
  // rawState is the newest snapshot from the service; the view is that with
  // this panel's pending requests laid on it, which is what everything draws.
  readonly property var rawState: SquelchService.snapshot
  property var pending: Model.emptyPending()
  property double nowMs: Date.now()
  readonly property real nowS: nowMs / 1000
  readonly property var view: Model.effective(rawState, pending, SquelchService.appliedMs, nowMs, SquelchService.down)
  readonly property bool carrier: !SquelchService.down
  readonly property var hero: Model.heroState(view, nowS)
  readonly property var header: Model.headerInfo(view, formatNumber)
  readonly property var tiles: Model.dnsTiles(view)
  readonly property var choices: Model.dnsChoices(view)
  readonly property var chip: Model.pauseChip(view)
  readonly property var netList: Model.orderNetworks(view.networks)
  readonly property var leaks: Model.leakGroups(view, pending)
  readonly property var leakExtra: Model.extraResolver(view)
  readonly property var headlineInfo: Model.headline(view, nowS)
  readonly property var alerts: Model.glanceAlerts(view, nowS, pending)
  readonly property var barState: Model.barStrip(view, pending, nowS)

  // When the Pi-hole's numbers were last known to be good: with the link
  // down they are old, and the route page says how old.
  property double statsGoodAt: 0

  onRawStateChanged: {
    nowMs = Date.now()
    pending = Model.reconcilePending(pending, rawState, nowMs)
    var p = rawState.pihole
    if (p.api === "ok" && p.reachable && rawState.link.kind !== "none") statsGoodAt = nowMs
    wdSync()
  }

  // Counts a pause, a failover or a watchdog timer down and lets pending
  // requests expire, only while the panel is open and there is something to
  // count.
  Timer {
    interval: 1000
    repeat: true
    running: root.opened && Model.needsClock(root.view, root.pending, root.nowS, { view: root.page })
    onTriggered: {
      root.nowMs = Date.now()
      root.pending = Model.reconcilePending(root.pending, root.rawState, root.nowMs)
    }
  }

  // The panel has finished opening (the CRT power-on is over); the shot
  // harness waits for it.
  property bool settled: false
  Timer { id: settleTimer; interval: 320; onTriggered: root.settled = root.opened }

  // -------------------------------------------------------------- pages
  // "route" | "wifi" | "dns" | "watchdog". ←→ and 1-4 step through them, the
  // route's nodes open theirs, and each opening starts on Model.firstPage
  // (the Wi-Fi list when there is no link).
  property string page: "route"
  readonly property var pageList: Model.pageList(view)

  onPageListChanged: if (pageList.indexOf(page) < 0) setPage("route", true)

  // viaPointer: a click opened it. Either way the new page shows no cursor
  // until an arrow asks for one, so a stray Enter changes nothing.
  function setPage(next, viaPointer) {
    if (pageList.indexOf(next) < 0 || next === page) return
    var effects = Model.pageEffects(page, next)
    closeTransients()
    page = next
    if (next === "watchdog") wdOpen()
    cursorActive = false
    cursorPointer = false
    cursor = Model.initialCursor(rows, page)
    pointerGate.reset()
    for (var i = 0; i < effects.length; i++) if (effects[i].run === "scan") scanIfStale(effects[i].ifStaleS)
    scrollTop()
  }

  // The old views' names, for IPC and scripts: main is the route.
  function openView(name, viaPointer) {
    var p = Model.pageName(name)
    if (p !== "") setPage(p, viaPointer)
  }

  // Backspace and the detail's ‹: out of a detail, else to the first page.
  function goBack(viaPointer) {
    if (wdTicket !== null) { wdSetTicket(null); return }
    if (page !== "route") setPage("route", viaPointer)
  }

  // A node of the route was clicked: its cursor stop, then its page.
  function openRouteNode(id) {
    var target = Model.routeTarget(view, id)
    if (target === "") return
    var at = routeStops.indexOf(id)
    if (at >= 0) setCursor("route", at)
    setPage(target, true)
  }

  function scrollTop() {
    var c = popup.loadedContent
    if (c) c.scrollTop()
  }

  function ageText(a) {
    if (a === null) return ""
    if (a.unit === "now") return tr.t("age.now")
    return tr.t("age." + a.unit).arg(a.n)
  }

  // The head of the Wi-Fi page's list: how long ago it was scanned.
  readonly property string nearbyTitle: {
    if (view.scan.running) return tr.t("net.titleScanning")
    var a = ageText(Model.ageParts(view.scan.lastScanAgeS))
    return a === "" || !view.radio.wifiEnabled ? tr.t("net.title") : tr.t("net.titleAge").arg(a)
  }

  // The age of the Pi-hole's numbers while the link is down, once it is a
  // minute or more.
  readonly property string statsAgeText: {
    if (statsGoodAt <= 0 || view.link.kind !== "none") return ""
    var a = Model.ageParts((nowMs - statsGoodAt) / 1000)
    return a === null || a.unit === "now" ? "" : ageText(a)
  }

  function formatClock(sec) {
    return Qt.locale(Commons.I18n.formatLocale).toString(new Date(sec * 1000), "HH:mm")
  }

  // The watchdog's clock for Model's words: "14:02", "2 Nov", "Mon 09:14".
  readonly property var timeFmt: ({
    clock: function(sec) { return root.formatClock(sec) },
    date: function(sec) { return Qt.locale(Commons.I18n.formatLocale).toString(new Date(sec * 1000), "d MMM") },
    stamp: function(sec) { return Qt.locale(Commons.I18n.formatLocale).toString(new Date(sec * 1000), "ddd HH:mm") }
  })

  // The DNS page's failover line.
  readonly property var failoverData: Model.failoverInfo(view)
  readonly property bool failoverActive: failoverData.state === "active"
  readonly property string failoverText: {
    var f = failoverData
    var name = tr.t("fallback." + f.fallback)
    if (f.state === "off") return tr.t("failover.off")
    if (f.state === "armed") return tr.t("failover.armed").arg(name)
    return f.sinceS > 0 ? tr.t("failover.activeSince").arg(name).arg(formatClock(f.sinceS)) : tr.t("failover.active").arg(name)
  }

  // ------------------------------------------------------ transient UI
  property string passwordFor: ""
  property string passwordError: ""
  property string armedUuid: ""
  property double armedAt: 0
  // A destructive stop that asks twice (Model.armKey): the key of the one
  // asked, and when.
  property string askedKey: ""
  property double askedAt: 0
  // kind: "replace" (DNS the user set by hand is about to be replaced) or
  // "leave" (switching from the Pi-hole to Automatic: asked first, inline)
  property var confirm: ({ open: false, verb: "", servers: "", kind: "" })
  property var dnsNote: ({ tone: "", text: "" })
  property string netNote: ""
  property var netFail: ({ id: "", text: "" })
  property bool copied: false
  property var secretRun: null

  readonly property var captionContext: ({
    connectId: pending.connectId, disconnecting: pending.disconnecting, forgetUuid: pending.forgetUuid,
    failId: netFail.id, failText: netFail.text, armedUuid: armedUuid, connectivity: view.link.connectivity
  })

  Timer { id: noteTimer; interval: 7000; onTriggered: { root.dnsNote = ({ tone: "", text: "" }); root.netNote = ""; root.netFail = ({ id: "", text: "" }); root.wdNote = ""; root.wdPinNote = "" } }
  Timer { id: armTimer; interval: 4000; onTriggered: { root.armedUuid = ""; root.askedKey = "" } }
  Timer { id: copiedTimer; interval: 1300; onTriggered: root.copied = false }

  function setDnsNote(tone, text) {
    dnsNote = ({ tone: tone, text: text })
    noteTimer.restart()
  }

  function setNetNote(text) {
    netNote = text
    noteTimer.restart()
  }

  // The words for a failed action. "skipped" is the backend finding nothing
  // to do: no words.
  function failureText(f) {
    switch (f.code) {
    case "wrongPassword": return tr.t("err.wrongPassword")
    case "noAnswer": return tr.t("err.noAnswer")
    case "timeout": return tr.t("err.timeout")
    case "tooSoon": return f.retryInS > 0 ? tr.t("err.tooSoonIn").arg(f.retryInS) : tr.t("err.tooSoon")
    case "busy": return tr.t("err.busy")
    case "skipped": return ""
    default: return f.text !== "" ? tr.t("err.failed").arg(f.text) : tr.t("err.generic")
    }
  }

  // Everything that belongs to one opening of the panel. The passphrase is
  // not kept anywhere but in its field, which clears itself when its row
  // closes. The watchdog list's held order is one of them: it lasts from the
  // panel opening to its closing, across the pages.
  function resetUi() {
    closeTransients()
    wdOrder = []
    dnsNote = ({ tone: "", text: "" })
    netNote = ""
    netFail = ({ id: "", text: "" })
    copied = false
    wipeSecrets()
  }

  // What belongs to the page being left: a passphrase row, an armed Forget or
  // question, the DNS confirm, the watchdog's detail and fields.
  function closeTransients() {
    passwordFor = ""
    passwordError = ""
    armedUuid = ""
    askedKey = ""
    confirm = ({ open: false, verb: "", servers: "", kind: "" })
    wdReset()
  }

  function wipeSecrets() {
    if (secretRun) secretRun.wipe()
    secretRun = null
  }

  onOpenedChanged: {
    SquelchService.setOpen(root, opened)
    if (opened) {
      resetUi()
      settled = false
      settleTimer.restart()
      nowMs = Date.now()
      pending = Model.reconcilePending(pending, rawState, nowMs)
      // Glance first: every opening starts on its first page, cursor hidden.
      page = Model.firstPage(view)
      if (page === "watchdog") wdOpen()
      wdHold()
      cursorActive = false
      cursor = Model.initialCursor(rows, page)
      pointerGate.reset()
      scrollTop()
    } else {
      settleTimer.stop()
      settled = false
      resetUi()
    }
  }

  Component.onDestruction: SquelchService.setOpen(root, false)

  // ------------------------------------------------------------- cursor
  // One cursor: an item of a row of Model.focusRows. ↑↓ walk every item in
  // reading order (Model.stepFocus), the pointer moves the same cursor
  // (hoverCursor), so the screen never has two. It starts hidden; the first
  // arrow shows it.
  property bool cursorActive: false
  // Whether the pointer put the cursor where it is.
  property bool cursorPointer: false
  property var cursor: ({ row: "route", item: 0 })
  property int lastRowIndex: 0

  // The route's nodes that open a page, left to right.
  readonly property var routeStops: Model.routeStops(view)

  readonly property var rows: Model.focusRows(view, page === "watchdog" ? wdRowsCtx : { view: page, confirm: confirm.open }, pending, netList)
  readonly property string rowsSig: page + ":" + rows.map(function(r) { return r.id }).join(",")

  onRowsChanged: {
    var c = Model.settleCursor(rows, cursor, lastRowIndex)
    if (c.row !== cursor.row || c.item !== cursor.item) cursor = c
    var i = Model.rowIndex(rows, cursor.row)
    if (i >= 0) lastRowIndex = i
  }
  onRowsSigChanged: pointerGate.reset()

  // An armed Forget, or a question asked, does not outlive the cursor's
  // visit to its stop, whether the keyboard or the pointer moved it.
  onCursorChanged: {
    if (armedUuid !== "" && !cursorOnArmed()) disarmForget()
    if (askedKey !== "" && cursorArmKey() !== askedKey) unask()
  }

  function cursorOnArmed() {
    return Model.cursorOnArmed(armedUuid, cursorActive, cursor, netList, view.link.uuid)
  }

  function cursorItemName() {
    var i = Model.rowIndex(rows, cursor.row)
    if (i < 0) return ""
    return rows[i].items[Math.min(cursor.item, rows[i].items.length - 1)]
  }

  function cursorArmKey() {
    return cursorActive ? Model.armKey(cursor.row, cursorItemName(), wdTicketMac) : ""
  }

  function has(row, item) {
    return cursorActive && cursor.row === row && (item === undefined || cursor.item === item)
  }

  function setCursor(row, item) {
    cursorActive = true
    cursorPointer = true
    cursor = ({ row: row, item: item === undefined ? 0 : item })
  }

  // Hover moves the cursor only when the pointer itself moved: rows that
  // scroll or appear under a parked pointer get hover events too, and must
  // not take the cursor from the keyboard.
  function hoverCursor(item, mouse, row, itemIndex) {
    var at = mouse && mouse.position !== undefined ? mouse.position : mouse
    if (!pointerGate.moved(item, at)) return false
    setCursor(row, itemIndex)
    return true
  }

  PointerMoveGate {
    id: pointerGate
    referenceItem: popup.loadedContent
  }

  // A click on a stop does what Enter does there: the cursor moves to it,
  // an armed Forget on it is confirmed, any other is dropped. The card is
  // the exception: its buttons keep their words (Disconnect, Share QR,
  // Speed test) while its Forget is up, so a click on one does what it
  // says and drops the Forget. The card's Forget is confirmed where it was
  // asked: Delete again, or a second right-click (cardRightClick).
  function clickStop(row, item) {
    setCursor(row, item)
    if (row !== "card" && cursorOnArmed()) {
      if (Date.now() - armedAt > 400) confirmForget()
      return
    }
    disarmForget()
    activateCursor()
  }

  function moveCursor(dy) {
    cursorPointer = false
    cursor = Model.stepFocus(rows, cursor, dy)
  }

  // A page scrolls inside its own box; keep the cursor in view.
  function ensureCursorVisible(item) {
    for (var p = item ? item.parent : null; p; p = p.parent) {
      if (p.cursorScroll === true) {
        var maxY = Math.max(0, p.contentHeight - p.height)
        if (maxY <= 0) return
        var margin = 4
        var top = item.mapToItem(p.contentItem, 0, 0).y
        var was = p.contentY
        if (top < p.contentY + margin) p.contentY = Math.max(0, top - margin)
        else if (top + item.height > p.contentY + p.height - margin) p.contentY = Math.min(maxY, top + item.height + margin - p.height)
        if (p.contentY !== was) pointerGate.reset()
        return
      }
    }
  }

  // --------------------------------------------------------------- keys
  // A held key acts once: Esc, Enter, p, r and Delete fire on the press and
  // ignore the key's auto-repeat (and a second press within 80 ms). Movement
  // repeats.
  readonly property int repeatGap: 80
  property var keyTimes: ({})
  property bool keyAutoRepeat: false

  function fresh(name) {
    var ok = Model.freshGate(keyTimes, name, Date.now(), repeatGap)
    return ok && !keyAutoRepeat
  }

  function noteKey(event) {
    keyAutoRepeat = event.isAutoRepeat
    if (keyAutoRepeat) Qt.callLater(function() { root.keyAutoRepeat = false })
  }

  // The keys go back to the key gate (a field is done with them).
  function focusKeys() {
    var c = popup.loadedContent
    if (c && c.keyTarget) c.keyTarget.forceActiveFocus()
  }

  // Esc steps back one level (Model.escapeStep): an armed Forget or
  // question, the DNS confirm, the passphrase row, the watchdog's PIN field,
  // its default confirm and its detail, then the panel.
  function handleEscape() {
    var step = Model.escapeStep({
      armed: armedUuid !== "", asked: askedKey !== "", confirm: confirm.open, password: passwordFor !== "",
      pin: wdPinOpen, flip: wdFlip, ticket: wdTicket !== null
    })
    if (step === "disarm") disarmForget()
    else if (step === "unask") unask()
    else if (step === "confirm") confirmCancel()
    else if (step === "password") cancelPassword()
    else if (step === "pin") wdClosePin()
    else if (step === "flip") wdFlip = false
    else if (step === "ticket") wdSetTicket(null)
    else close()
  }

  function activateCursor() {
    var i = Model.rowIndex(rows, cursor.row)
    if (i < 0) return
    var row = rows[i]
    var item = row.items[Math.min(cursor.item, row.items.length - 1)]
    var id = row.id
    if (id === "route") openView(Model.routeTarget(view, item), false)
    else if (id === "hero") heroAction()
    else if (id === "portal") openPortal()
    else if (id === "pause") togglePause()
    else if (id === "ip") copyIp()
    else if (id === "radio") toggleRadio()
    else if (id === "card") {
      if (item === "disconnect") disconnectNet()
      else if (item === "qr") summonQr()
      else if (item === "speed") summonSpeed()
    } else if (id === "scan") scan()
    else if (id.indexOf("net:") === 0) activateNet(parseInt(id.substring(4), 10))
    else if (id === "bypass") fixBypass()
    else if (id.indexOf("leak:") === 0) pinOne(parseInt(id.substring(5), 10))
    else if (id === "pinall") pinAll()
    else if (id === "admin") openAdmin()
    else if (id === "confirm") { if (item === "replace") confirmReplace(); else confirmCancel() }
    else if (id.indexOf("choice:") === 0) tapTile(id.substring(7), true)
    else if (page === "watchdog") wdActivate(id, item)
  }

  // Delete asks to forget the saved network under the cursor (the one in
  // use, on the card, included), and a second press confirms.
  function deleteKey() {
    if (!cursorActive) return
    var uuid = Model.cursorUuid(cursor, netList, view.link.uuid)
    if (uuid === "") return
    if (armedUuid !== "" && armedUuid === uuid) {
      // Asked, and answered by a new press, not by the repeat of the first.
      if (!keyAutoRepeat && Date.now() - armedAt > 400) confirmForget()
    } else armForgetUuid(uuid)
  }

  // A stop that asks twice (Model.armKey): the first press asks, a second on
  // the same stop, a moment later, runs it.
  function ask(key, run) {
    if (key === "") { run(); return }
    if (askedKey === key) {
      if (!keyAutoRepeat && Date.now() - askedAt > 400) {
        unask()
        run()
      }
      return
    }
    askedKey = key
    askedAt = Date.now()
    armTimer.restart()
  }

  function unask() {
    askedKey = ""
    if (armedUuid === "") armTimer.stop()
  }

  // ----------------------------------------------------------- actions
  Component { id: runnerComp; ActionRunner {} }

  // Run `argv` (an array, never a shell) and call cb(result) when it is done.
  // opts.secret: written to its stdin as one line, then forgotten.
  function runCli(argv, opts, cb) {
    if (!argv) return false
    var o = opts || {}
    var hasSecret = o.secret !== undefined
    var r = runnerComp.createObject(root, {
      command: argv, hasSecret: hasSecret, secret: hasSecret ? o.secret : "",
      timeoutMs: o.timeoutMs ? o.timeoutMs : Model.ACTION_DEADLINE_MS, done: cb
    })
    if (!r) return false
    if (hasSecret) secretRun = r
    r.running = true
    return true
  }

  function setPending(patch) { pending = Model.withPending(pending, patch, Date.now()) }

  // -- DNS
  // One DNS change at a time: while one is pending, no new one starts.
  function runDns(verb, force) {
    if (pending.dns !== "") return
    var argv = Model.argvDns(bin, verb, force)
    if (!argv) return
    dnsNote = ({ tone: "", text: "" })
    setPending({ dns: verb })
    runCli(argv, {}, function(res) {
      if (res.ok) {
        // `squelch dns pihole` checks with a canary that must come back blocked;
        // if it did not, say why.
        var unverified = Model.verifyNote(verb, res)
        if (unverified !== "") setDnsNote("warning", tr.t("dns.unverified").arg(unverified))
        return
      }
      setPending({ dns: "" })
      var f = Model.failure(res)
      if (f.code === "confirm") {
        openConfirm({ open: true, verb: verb, servers: Model.confirmServers(res.detail, view), kind: "replace" })
        return
      }
      var words = failureText(f)
      if (words !== "") setDnsNote("urgent", words)
    })
  }

  // The inline confirm opens; from the keyboard it takes the cursor, on
  // Cancel (one ↑ and Enter goes ahead).
  function openConfirm(c) {
    confirm = c
    if (cursorActive && !cursorPointer) {
      var at = Model.confirmCursor(rows)
      if (at !== null) cursor = at
    }
  }

  // A tap on a resolver choice (Model.tapPlan). Leaving the Pi-hole is two
  // steps: the tap only asks ("Stop using Pi-hole? Use automatic DNS ·
  // Cancel"), and nothing runs until that is answered.
  function tapTile(name) {
    var plan = Model.tapPlan(name, view)
    if (plan.action === "none") return
    if (plan.action === "setup") { setup(); return }
    if (pending.dns !== "") return
    if (plan.action === "confirm") {
      openConfirm({ open: true, verb: plan.verb, servers: "", kind: plan.kind })
      return
    }
    confirm = ({ open: false, verb: "", servers: "", kind: "" })
    runDns(plan.verb, false)
  }

  // The yes of the inline confirm: switch away from the Pi-hole (a "leave"),
  // or replace the DNS that was set by hand (--force).
  function confirmReplace() {
    if (!confirm.open) return
    var verb = confirm.verb
    var force = confirm.kind !== "leave"
    confirm = ({ open: false, verb: "", servers: "", kind: "" })
    runDns(verb, force)
  }

  function confirmCancel() {
    confirm = ({ open: false, verb: "", servers: "", kind: "" })
  }

  function togglePause() {
    if (!chip.enabled) return
    var now = Date.now()
    var done = function(patch) {
      return function(res) {
        if (res.ok) { SquelchService.refresh(); return }
        setPending(patch)
        var words = failureText(Model.failure(res))
        if (words !== "") setDnsNote("urgent", words)
      }
    }
    if (chip.mode === "pause") {
      setPending({ pause: "pause", pauseUntilMs: now + Model.PAUSE_SECONDS * 1000 })
      runCli(Model.argvPause(bin, Model.PAUSE_SECONDS), {}, done({ pause: "", pauseUntilMs: 0 }))
    } else {
      setPending({ pause: "resume" })
      runCli(Model.argvResume(bin), {}, done({ pause: "" }))
    }
  }

  // This link's queries can skip the Pi-hole: apply it to the link in use.
  function fixBypass() { runDns("pihole", false) }

  // The one corrective step the state offers (Model.heroState's `action`).
  function heroAction() {
    switch (hero.action) {
    case "setup":
    case "signin": setup(); break
    case "usepihole": tapTile("pihole"); break
    case "pin": fixBypass(); break
    }
  }

  // Pin saved profiles that are not in use: a list of uuids, one command.
  function pinUuids(uuids) {
    if (uuids.length === 0 || pending.dns !== "" || pending.pinUuid !== "") return
    var argv = Model.argvPin(bin, uuids)
    if (!argv) return
    setPending({ pinUuid: uuids.join(" ") })
    runCli(argv, {}, function(res) {
      if (res.ok) return
      setPending({ pinUuid: "" })
      var words = failureText(Model.failure(res))
      if (words !== "") setDnsNote("urgent", words)
    })
  }

  function pinAll() {
    var g = leaks.profiles
    if (g && g.pinnable) pinUuids(g.uuids)
  }

  function pinOne(i) {
    var g = leaks.profiles
    if (g && g.items[i] && g.items[i].uuid !== "") pinUuids([g.items[i].uuid])
  }

  function openAdmin() {
    var argv = Model.argvOpenUrl(view.pihole.adminUrl)
    if (!argv) return
    Quickshell.execDetached(argv)
    close()
  }

  function setup() {
    // No address: setup asks for it, so a guess never becomes the pinned one.
    var argv = Model.argvTerminal("setup", bin)
    if (!argv) return
    Quickshell.execDetached(argv)
    close()
  }

  // -- Watchdog (a qberrypi: WatchdogPage, DevicePage, AlertPage)
  // The page's state lives here, as the other pages' does: reset when the
  // page is left or the panel closes, and nothing but the held order survives
  // a state update. The held order lives longer than a visit: it is the
  // panel's.
  //   wdOrder     the macs in the order the list keeps while the panel is open
  //               (Model.holdOrder); set when the panel opens (or when the
  //               first devices arrive), updated as devices come and go,
  //               kept across the pages, cleared when the panel closes
  //   wdTicket    null, { kind: "device", mac } or { kind: "alert", alertId }:
  //               the detail page that is open
  //   wdFlip      the default's confirm is open
  //   wdPinOpen   the PIN field is open
  //   wdNote      an inline note (a failed action), cleared by noteTimer
  //   wdPinNote   the same, by the PIN
  //   wdRunning   actions of the page that have not answered yet; wdSettling
  //               is the moment after one succeeded, until the next state
  //               shows what it did: wdBusy (either) keeps a detail's buttons
  //               from running twice. An action that comes in that time is
  //               not lost: it waits in wdQueue (Model.queueAction) and runs
  //               after the one before it and its settle; wdCurrent names the
  //               one running or just done
  //   wdEditing   a text field of the page (the label, the PIN) has the keys
  property var wdOrder: []
  property var wdTicket: null
  property bool wdFlip: false
  property bool wdPinOpen: false
  property string wdNote: ""
  property string wdPinNote: ""
  property int wdRunning: 0
  property bool wdSettling: false
  property var wdQueue: []
  property string wdCurrent: ""
  property bool wdLabelFocus: false
  property bool wdPinFocus: false
  readonly property bool wdEditing: wdLabelFocus || wdPinFocus
  readonly property bool wdBusy: wdRunning > 0 || wdSettling

  // A detail is closing or changing: the label field, if it holds an edit,
  // sends it now. The PIN's Set was pressed from the keyboard: the PIN field
  // submits. The label row got Enter: the label field takes the keys.
  signal wdCommitRequested()
  signal wdPinSubmitRequested()
  signal wdLabelFocusRequested()
  // A label did not get to the Pi: a field of that device shows its name again.
  signal wdLabelFailed(string mac)

  Timer {
    id: wdSettleTimer
    interval: 1500
    onTriggered: {
      root.wdSettling = false
      root.wdCurrent = ""
      root.wdDrain()
    }
  }

  // The device the open detail is about ("" for none, or for an alert that
  // names no device: the ARP spoof's).
  readonly property string wdTicketMac: {
    if (wdTicket === null) return ""
    if (wdTicket.kind === "device") return wdTicket.mac
    var call = Model.callOf(view, wdTicket.alertId)
    return call !== null && call.mac !== null ? call.mac : ""
  }
  readonly property var wdRowsCtx: ({
    view: "watchdog", flip: wdFlip, ticket: wdTicket, pinOpen: wdPinOpen, order: wdOrder, nowS: nowS
  })

  // The page is left or the panel closes: what the label field holds is sent
  // first (the field commits once: it knows what was sent), then the visit's
  // state goes. The held order stays (see wdOrder).
  function wdReset() {
    wdCommitRequested()
    wdTicket = null
    wdFlip = false
    wdPinOpen = false
    wdNote = ""
    wdPinNote = ""
    wdLabelFocus = false
    wdPinFocus = false
  }

  // The held order: the devices' own (alerting and new first, labelled, then
  // by address, offline last) when there is none yet, which is when the panel
  // opens or the first devices arrive; after that the same places, with the
  // devices that came put in front of the offline ones and those that went
  // dropped.
  function wdHold() {
    var next = Model.holdOrder(wdOrder, rawState.watchdog.bay.jacks)
    if (next.join(",") !== wdOrder.join(",")) wdOrder = next
  }

  // Entering the page: a fresh visit (the order is the panel's and is kept).
  function wdOpen() {
    wdReset()
    wdHold()
  }

  // A new snapshot while the panel is open: the order is kept up, and on the
  // page a detail whose subject is gone closes.
  function wdSync() {
    if (!opened) return
    wdHold()
    if (page !== "watchdog") return
    if (wdTicket !== null && wdTicket.kind === "alert" && Model.callOf(rawState, wdTicket.alertId) === null) wdSetTicket(null)
    if (wdTicket !== null && wdTicket.kind === "device" && Model.jackOf(rawState, wdTicket.mac) === null) wdSetTicket(null)
  }

  // Open, switch or close the detail. An edit in the label field is sent
  // first (a detail going away ends the field's focus). The cursor goes to
  // the detail's first stop, or back to the row it came from.
  function wdSetTicket(ticket) {
    wdCommitRequested()
    var from = wdTicket
    wdTicket = ticket
    askedKey = ""
    if (ticket === null || ticket.kind !== "device") {
      wdLabelFocus = false
      wdReturnFocus()
    }
    if (ticket !== null) cursor = Model.initialCursor(rows, "watchdog")
    else if (from !== null) {
      var back = from.kind === "device" ? "dev:" + from.mac : "call:" + from.alertId
      if (Model.rowIndex(rows, back) >= 0) cursor = ({ row: back, item: 0 })
    }
    scrollTop()
  }

  // A click or Enter on a device's row: its detail opens, or closes.
  function wdToggleDevice(mac) {
    if (typeof mac !== "string" || mac === "") return
    wdFlip = false
    if (wdTicket !== null && wdTicket.kind === "device" && wdTicket.mac === mac) { wdSetTicket(null); return }
    wdSetTicket({ kind: "device", mac: mac })
  }

  // "Open device" on an alert's detail: that device's detail.
  function wdOpenDevice(mac) {
    if (typeof mac !== "string" || mac === "" || Model.jackOf(view, mac) === null) return
    wdFlip = false
    wdSetTicket({ kind: "device", mac: mac })
  }

  // A click or Enter on an alert: its detail opens, or closes.
  function wdOpenAlert(alertId) {
    if (typeof alertId !== "number") return
    wdFlip = false
    if (wdTicket !== null && wdTicket.kind === "alert" && wdTicket.alertId === alertId) { wdSetTicket(null); return }
    if (Model.callOf(view, alertId) === null) return
    wdSetTicket({ kind: "alert", alertId: alertId })
  }

  // The default for devices: to "ads allowed" asks first (the confirm under
  // it); back to "ads blocked" is at once.
  function wdPressKey() {
    if (view.watchdog.exemptDefault) {
      wdFlip = false
      wdAction("exempt-default", ["off"])
    } else wdFlip = !wdFlip
  }

  function wdConfirmFlip() {
    if (!wdFlip) return
    wdFlip = false
    wdAction("exempt-default", ["on"])
  }

  function wdCancelFlip() { wdFlip = false }

  function setWdNote(text) {
    wdNote = text
    noteTimer.restart()
  }

  // One `squelch watchdog <verb>` (Model.argvWatchdog builds it). When it
  // succeeds the watcher is told to read the devices again so the list shows
  // the edit at once; when it fails the page says why, inline. One at a time:
  // while one runs, and for a moment after it succeeded (until the state has
  // had its turn), a detail's buttons are dead so none runs twice, and an
  // action that still comes (the label's commit when the field loses the
  // keys, a key press) is not dropped: it waits in wdQueue and runs when the
  // ones before it are done (wdDrain). Only a full queue, or a PIN (which
  // never waits), is refused: the note says busy, and the caller learns it
  // from the return value (true: it runs now or later).
  // opts: { secret } goes to the child's stdin (the PIN), { chain } lets an
  // action that follows another one start inside that moment, { silent }
  // leaves the notes to `done` and the caller.
  function wdAction(verb, args, done, opts) {
    var o = opts || {}
    if (wdRunning === 0 && (!wdSettling || o.chain === true)) return wdStart(verb, args, done, o)
    if (!Model.argvWatchdog(bin, verb, args)) return false
    var q = Model.queueAction(wdQueue, { verb: verb, args: args, done: done, opts: o }, wdCurrent)
    if (!q.took) {
      if (o.secret !== undefined) o.secret = ""
      if (o.silent !== true) setWdNote(strings.t("err.busy"))
      return false
    }
    wdQueue = q.queue
    return true
  }

  // Runs one now: the caller has made sure none is running.
  function wdStart(verb, args, done, o) {
    var argv = Model.argvWatchdog(bin, verb, args)
    if (!argv) return false
    var silent = o.silent === true
    wdNote = ""
    wdRunning++
    wdCurrent = Model.actionKey(verb, args)
    var started = runCli(argv, o, function(res) {
      wdRunning = Math.max(0, wdRunning - 1)
      if (res.ok) {
        SquelchService.send("devices")
        wdSettling = true
        wdSettleTimer.restart()
      } else {
        wdCurrent = ""
        if (!silent) {
          var words = failureText(Model.failure(res))
          if (words !== "") setWdNote(words)
        }
      }
      if (typeof done === "function") done(res)
      wdDrain()
    })
    // The PIN: the runner has its own copy, written to the child's stdin and
    // cleared there; this object (which the callback's closure keeps alive)
    // must not hold it until the child exits.
    if (o.secret !== undefined) o.secret = ""
    if (!started) {
      wdRunning = Math.max(0, wdRunning - 1)
      wdCurrent = ""
    }
    return started
  }

  // The next waiting action, once nothing runs and the last one has settled.
  function wdDrain() {
    while (wdQueue.length > 0 && wdRunning === 0 && !wdSettling) {
      var next = wdQueue[0]
      wdQueue = wdQueue.slice(1)
      wdStart(next.verb, next.args, next.done, next.opts)
    }
  }

  // Dismiss all, and an alert's Dismiss (both clear the Pi's screen).
  function wdDismissAll() {
    if (view.watchdog.bay.calls.length === 0) return
    wdAction("ack-all", [], function(res) {
      if (res.ok && wdTicket !== null && wdTicket.kind === "alert") wdSetTicket(null)
    })
  }

  function wdDismiss(alertId) {
    wdAction("ack", [alertId], function(res) {
      if (res.ok && wdTicket !== null && wdTicket.kind === "alert" && wdTicket.alertId === alertId) wdSetTicket(null)
    })
  }

  // Mark known puts the device on this PC's list and settles the alerts that
  // said it was new (the Pi would otherwise keep raising them).
  function wdKnow(mac) {
    var calls = Model.newDeviceCalls(view, mac)
    wdAction("know", [mac], function(res) { if (res.ok) wdAckEach(calls) })
  }

  function wdAckEach(ids) {
    if (ids.length === 0) return
    wdAction("ack", [ids[0]], function(res) { if (res.ok) wdAckEach(ids.slice(1)) }, { chain: true })
  }

  // Ads for the open device: blocked or pass.
  function wdPatch(mac, want) {
    var jack = Model.jackOf(view, mac)
    if (!jack || !Model.patchWanted(jack, want, nowS)) return
    wdAction("patch", [mac, want])
  }

  // Allow ads for a while: secs 0 ends it, 300, 1800 or 3600 starts it.
  function wdGate(mac, secs) { wdAction("gate", [mac, secs]) }

  // The label field's edit, as typed. True: it was sent or waits its turn (a
  // failure shows as wdLabelFailed, which the field answers by showing the
  // device's name again); false: it was refused (busy, said inline) and the
  // field must not look as if it were saved.
  function wdLabel(mac, text) {
    return wdAction("label", [mac, text], function(res) { if (!res.ok) wdLabelFailed(mac) })
  }

  // The PIN. Set and Change open the field (it takes the keys); the field's
  // text goes to `pin set` as the runner's stdin and nowhere else.
  function wdOpenPin() {
    wdPinNote = ""
    wdPinOpen = true
  }

  function wdClosePin() {
    wdPinOpen = false
    wdPinNote = ""
    wdPinFocus = false
    wdReturnFocus()
  }

  // Called with the PIN field: the digits are read, the field cleared in the
  // same breath, and they are not kept (the passphrase's way).
  function wdSubmitPin(field) {
    var pin = field.text
    field.text = ""
    if (!Model.validPin(pin)) {
      pin = ""
      wdPinNote = tr.t("wd.pin.four")
      noteTimer.restart()
      return
    }
    var started = wdAction("pin", ["set"], function(res) {
      secretRun = null
      if (res.ok) wdClosePin()
      else {
        wdPinNote = failureText(Model.failure(res))
        noteTimer.restart()
      }
    }, { secret: pin, silent: true })
    pin = ""
    if (!started) {
      wdPinNote = tr.t("err.busy")
      noteTimer.restart()
    }
  }

  // A text field of the page ("label" or "pin") took the keys, or let them go.
  function wdFieldFocus(which, on) {
    if (which === "pin") wdPinFocus = on
    else wdLabelFocus = on
    if (!on) wdReturnFocus()
  }

  function wdReturnFocus() {
    Qt.callLater(function() { if (root.opened && root.passwordFor === "" && !root.wdEditing) root.focusKeys() })
  }

  // Enter on a stop of the watchdog page. Each row's items are named in
  // Model.focusRows. Dismiss all, Forget device and Clear PIN ask first.
  function wdActivate(id, item) {
    var mac = wdTicketMac
    if (id.indexOf("dev:") === 0) wdToggleDevice(id.substring(4))
    else if (id.indexOf("call:") === 0) wdOpenAlert(parseInt(id.substring(5), 10))
    else if (id === "queue") ask(Model.armKey(id, item, mac), wdDismissAll)
    else if (id === "normal") wdPressKey()
    else if (id === "flip") { if (item === "flip") wdConfirmFlip(); else wdCancelFlip() }
    else if (id === "label") wdLabelFocusRequested()
    else if (id === "patch") wdPatch(mac, item)
    else if (id === "gate") wdGate(mac, item === "shut" ? 0 : parseInt(item, 10))
    else if (id === "tactions") wdTicketAction(item)
    else if (id === "pin") wdPinAction(item)
  }

  // The buttons of a detail. Both details name theirs in Model
  // (deviceActions, alertActions).
  function wdTicketAction(item) {
    if (wdTicket === null) return
    if (item === "close") { wdSetTicket(null); return }
    if (wdTicket.kind === "device") {
      var mac = wdTicket.mac
      if (item === "know") wdKnow(mac)
      else if (item === "forget") ask(Model.armKey("tactions", "forget", mac), function() { root.wdAction("forget", [mac]) })
      return
    }
    var call = Model.callOf(view, wdTicket.alertId)
    if (call === null) return
    if (item === "dismiss") wdDismiss(call.id)
    else if (item === "know" && call.mac !== null) wdKnow(call.mac)
    else if (item === "open") {
      var target = Model.alertOpenTarget(view, call)
      if (target !== null) wdOpenDevice(target.mac)
    }
  }

  function wdPinAction(item) {
    if (item === "clear") ask(Model.armKey("pin", "clear", ""), function() { root.wdAction("pin", ["clear"]) })
    else if (item === "cancel") wdClosePin()
    else if (item === "set" && wdPinOpen) wdPinSubmitRequested()
    else wdOpenPin()
  }

  // -- Wi-Fi
  function toggleRadio() {
    if (!view.radio.hwEnabled || pending.radio !== "") return
    var on = !view.radio.wifiEnabled
    setPending({ radio: on ? "on" : "off" })
    runCli(Model.argvRadio(bin, on), {}, function(res) {
      if (res.ok) return
      setPending({ radio: "" })
      var words = failureText(Model.failure(res))
      if (words !== "") setNetNote(words)
    })
  }

  // The scan button forces a scan (the backend throttles it).
  function scan() {
    if (view.scan.running || !view.radio.wifiEnabled) return
    setPending({ scanUntilMs: Date.now() + Model.SCAN_SPIN_MS })
    runCli(Model.argvScan(bin), {}, function(res) {
      if (res.ok) return
      setPending({ scanUntilMs: 0 })
      var words = failureText(Model.failure(res))
      if (words !== "") setNetNote(words)
    })
  }

  // Entering the Wi-Fi page: scan only if the last scan is older than
  // ifStaleS. The backend may decline ("skipped", "too-soon", "busy"), and
  // then nothing is said: it was not asked for.
  function scanIfStale(ifStaleS) {
    if (!view.radio.wifiEnabled) return
    setPending({ scanUntilMs: Date.now() + Model.SCAN_SPIN_MS })
    runCli(Model.argvScan(bin, ifStaleS), {}, function(res) {
      if (!res.ok) setPending({ scanUntilMs: 0 })
    })
  }

  function netById(id) {
    for (var i = 0; i < view.networks.length; i++) if (view.networks[i].id === id) return view.networks[i]
    return null
  }

  function activateNet(i) {
    var net = netList[i]
    if (!net) return
    if (armedUuid !== "") { disarmForget(); return }
    var plan = Model.connectPlan(net)
    if (plan === "none") return
    // One at a time, as a connect that is still going would be cut across.
    if (pending.connectId !== "" || pending.disconnecting) return
    netFail = ({ id: "", text: "" })
    if (passwordFor !== "" && passwordFor !== net.id) cancelPassword()
    if (plan === "disconnect") disconnectNet()
    else if (plan === "nmtui") openNmtui()
    else if (plan === "password") openPassword(net)
    else connectNet(net, "")
  }

  function connectNet(net, passphrase) {
    var argv = Model.argvConnect(bin, net.id)
    if (!argv) return
    passwordFor = ""
    passwordError = ""
    setPending({ connectId: net.id })
    // The passphrase goes in through stdin as one line, an empty one for an
    // open or saved network.
    var started = runCli(argv, { secret: passphrase, timeoutMs: 45000 }, function(res) {
      secretRun = null
      // A connect does not age out; its own answer ends it (a snapshot that
      // shows the network active may have done so already).
      setPending({ connectId: "" })
      if (res.ok) return
      var f = Model.failure(res)
      if (f.code === "enterprise") { openNmtui(); return }
      if (f.code === "wrongPassword" && !net.known && net.security !== "open" && net.security !== "owe") {
        passwordFor = net.id
        passwordError = tr.t("err.wrongPassword")
        return
      }
      var said = failureText(f)
      if (said === "") return
      netFail = ({ id: net.id, text: said })
      noteTimer.restart()
    })
    passphrase = ""
    if (!started) setPending({ connectId: "" })
  }

  function disconnectNet() {
    if (view.link.kind !== "wifi" || pending.disconnecting) return
    setPending({ disconnecting: true })
    runCli(Model.argvDown(bin), {}, function(res) {
      if (res.ok) return
      setPending({ disconnecting: false })
      var words = failureText(Model.failure(res))
      if (words !== "") setNetNote(words)
    })
  }

  function openPassword(net) {
    passwordError = ""
    passwordFor = net.id
  }

  function cancelPassword() {
    passwordFor = ""
    passwordError = ""
    Qt.callLater(function() { if (root.opened && root.passwordFor === "") root.focusKeys() })
  }

  // Called with the passphrase field: the passphrase is read, the field
  // cleared in the same breath, and neither is kept.
  function submitPassword(field) {
    var pass = field.text
    field.text = ""
    if (pass.length === 0 || passwordFor === "") return
    var net = netById(passwordFor)
    if (!net) { cancelPassword(); return }
    connectNet(net, pass)
    pass = ""
    Qt.callLater(function() { if (root.opened && root.passwordFor === "") root.focusKeys() })
  }

  // A right-click on the card asks to forget the line in use; a second one,
  // past the 400 ms guard, confirms it.
  function cardRightClick(uuid) {
    setCursor("card", 0)
    if (armedUuid !== "" && armedUuid === uuid) {
      if (Date.now() - armedAt > 400) confirmForget()
      return
    }
    armForgetUuid(uuid)
  }

  function armForget(i) {
    var net = netList[i]
    if (net) armForgetUuid(net.uuid)
  }

  function armForgetUuid(uuid) {
    if (uuid === "") return
    armedUuid = uuid
    armedAt = Date.now()
    armTimer.restart()
  }

  function disarmForget() {
    armedUuid = ""
    if (askedKey === "") armTimer.stop()
  }

  function confirmForget() {
    var uuid = armedUuid
    disarmForget()
    var argv = Model.argvForget(bin, uuid)
    if (!argv) return
    setPending({ forgetUuid: uuid })
    runCli(argv, {}, function(res) {
      if (res.ok) return
      setPending({ forgetUuid: "" })
      var words = failureText(Model.failure(res))
      if (words !== "") setNetNote(words)
    })
  }

  function openNmtui() {
    var argv = Model.argvTerminal("nmtui", bin)
    if (!argv) return
    Quickshell.execDetached(argv)
    close()
  }

  function openPortal() {
    var argv = Model.argvPortal(bin)
    if (!argv) return
    Quickshell.execDetached(argv)
    close()
  }

  // The share card and the speed test are shell plugins of their own
  // (omarchy.wifiqr, omarchy.speedtest), summoned the way the stock panel
  // does, with the connection this panel is showing.
  function summonQr() {
    if (!Model.canShareWifi(view) || !bar || !bar.shell) return
    var payload = {}
    if (view.link.device !== "") payload.iface = view.link.device
    if (view.link.ssid !== "") payload.ssid = view.link.ssid
    close()
    bar.shell.summon("omarchy.wifiqr", JSON.stringify(payload))
  }

  function summonSpeed() {
    if (view.link.kind === "none" || !bar || !bar.shell) return
    var name = view.link.kind === "wifi" ? (view.link.ssid || tr.t("header.wifi")) : tr.t("header.ethernet")
    close()
    bar.shell.summon("omarchy.speedtest", JSON.stringify({ connection: name }))
  }

  function copyIp() {
    var argv = Model.argvCopy(view.link.ip4)
    if (!argv) return
    Quickshell.execDetached(argv)
    copied = true
    copiedTimer.restart()
  }

  // ---------------------------------------------------------- NO CARRIER
  function restartBackend() { SquelchService.retryNow() }

  // -------------------------------------------------------------- IPC
  // Test-only override for the monitor name so offscreen tests can simulate
  // panel copies on separate monitors.
  property string testScreenName: ""
  readonly property string screenName: testScreenName !== "" ? testScreenName
    : (QsWindow.window && QsWindow.window.screen ? String(QsWindow.window.screen.name || "") : "")

  // The copy IPC should act on: the open one, else the one on the monitor
  // Hyprland has focused, else this one. Only the first live ShellIpc answers
  // a target, so without this a hotkey always hits monitor 1.
  function ipcCopy() {
    var copies = bar && typeof bar.moduleWidgets === "function" ? bar.moduleWidgets(moduleName) : []
    for (var i = 0; i < copies.length; i++) {
      if (copies[i] && copies[i].opened === true) return copies[i]
    }
    var focused = Hyprland.focusedMonitor ? String(Hyprland.focusedMonitor.name || "") : ""
    for (var j = 0; j < copies.length; j++) {
      if (copies[j] && focused !== "" && copies[j].screenName === focused) return copies[j]
    }
    return root
  }

  readonly property alias ipc: ipcHandler

  Commons.ShellIpc {
    id: ipcHandler
    target: "qqq.squelch"
    function open(): void { root.ipcCopy().open() }
    function close(): void { root.ipcCopy().close() }
    function show(): void { root.ipcCopy().open() }
    function hide(): void { root.ipcCopy().close() }
    function toggle(): void { root.ipcCopy().toggle() }
    // Open the panel on a page: "route" (or "main"), "wifi", "dns" or
    // "watchdog" (for scripts and screenshots; no synthetic input needed).
    function view(name: string): void {
      var c = root.ipcCopy()
      c.open()
      var p = Model.pageName(name)
      if (p !== "") c.setPage(p, false)
    }
  }

  // ---------------------------------------------------------- bar widget
  implicitWidth: barButton.implicitWidth
  implicitHeight: barButton.implicitHeight

  readonly property string barTipText: {
    var tip = Model.barTip(view)
    if (tip === "") return ""
    if (tip === "paused") return tr.t("glance.paused").arg(Model.formatCountdown(view.pihole.pauseRemainingS))
    return tr.t("bar." + tip)
  }

  BarStrip {
    id: barButton
    anchors.fill: parent
    bar: root.bar
    text: Model.linkGlyph(root.view)
    strip: root.barState
    tooltipText: root.barTipText
    onPressed: function(mouseButton) { root.toggle() }
  }

  // ============================================================== PANEL
  // The content keys off `opened` alone, never the card's internals (its
  // `shown` fade): the harness stubs don't model them, and content gated on
  // them can open empty in the real shell. tools/realshell-check proves it
  // shows inside the shell's own KeyboardPanel.

  // The words of the key line, by what the keys do here.
  readonly property var keyLineKeys: {
    if (!carrier) return [["tab", t("keys.panels")], ["⏎", t("keys.start")], ["esc", t("keys.close")]]
    if (passwordFor !== "") return [["⏎", t("keys.join")], ["esc", t("keys.cancel")]]
    if (armedUuid !== "" || askedKey !== "") return [["⏎", t("keys.confirm")], ["esc", t("keys.cancel")]]
    if (wdTicket !== null) return [["tab", t("keys.panels")], ["←→", t("keys.page")], ["↑↓⏎", t("keys.act")], ["esc", t("keys.back")]]
    var close = ["esc", t("keys.close")]
    var pages = ["←→", t("keys.page")]
    var tab = ["tab", t("keys.panels")]
    // Each line fits the 53 columns of the 326 px key line.
    if (page === "wifi") {
      var saved = cursorActive && Model.cursorUuid(cursor, netList, view.link.uuid) !== ""
      return saved ? [tab, pages, ["⏎", t("keys.act")], ["x", t("keys.forget")], close]
        : [tab, pages, ["↑↓⏎", t("keys.act")], ["r", t("keys.scan")], close]
    }
    if (page === "dns") return [tab, pages, ["↑↓⏎", t("keys.pick")], close]
    if (page === "watchdog") return [tab, pages, ["↑↓⏎", t("keys.open")], close]
    if (chip.mode === "resume") return [tab, pages, ["⏎", t("keys.open")], ["p", t("keys.resume")], close]
    return [tab, pages, ["↑↓⏎", t("keys.open")], ["p", t("keys.pause")], close]
  }

  // The panel's content once it is built (null until the first open), for
  // tests and tools/realshell-check.
  readonly property Item loadedContent: popup.loadedContent

  KeyboardPanel {
    id: popup
    anchorItem: barButton
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: popup.loadedContent ? popup.loadedContent.keyTarget : null
    // The family's 380 px panel: 326 px of content inside the shell's
    // padding and the frame.
    contentWidth: popup.fittedContentWidth(Commons.Style.space(380))
    contentHeight: popup.fittedContentHeight(popup.loadedContent ? popup.loadedContent.implicitHeight : Commons.Style.space(200))
    content: panelContent
  }

  Component {
    id: panelContent

    PanelKeyCatcher {
      id: keyCatcher
      objectName: "squelchKeys"
      // The passphrase field owns the keys while its row is open, and so do
      // the watchdog's label and PIN fields while one of them has the focus.
      blocked: root.passwordFor !== "" || root.wdEditing
      implicitHeight: frame.implicitHeight

      readonly property Item keyTarget: keyGate

      function scrollTop() { pageView.contentY = 0 }

      Component.onCompleted: {
        Qt.callLater(function() { if (root.opened) keyGate.forceActiveFocus() })
      }

      onMoveRequested: function(dx, dy) {
        if (!root.carrier) return
        if (dx !== 0) {
          tabs.handleMove(dx)
          return
        }
        // The first arrow only shows the cursor.
        if (!root.cursorActive) {
          root.cursorActive = true
          root.cursorPointer = false
          if (Model.rowIndex(root.rows, root.cursor.row) < 0) root.cursor = Model.initialCursor(root.rows, root.page)
          return
        }
        root.moveCursor(dy)
      }
      onActivateRequested: {
        if (!root.fresh("activate")) return
        if (!root.carrier) { root.restartBackend(); return }
        if (root.cursorOnArmed()) {
          if (Date.now() - root.armedAt > 400) root.confirmForget()
          return
        }
        // A Forget the cursor is not on is dropped, and Enter does what it
        // says where the cursor is.
        root.disarmForget()
        if (root.cursorActive) root.activateCursor()
      }
      onCloseRequested: if (root.fresh("esc")) root.handleEscape()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onDeleteRequested: if (root.fresh("delete")) root.deleteKey()
      onTextKey: function(t) {
        var k = t.toLowerCase()
        if (k === "p") { if (root.fresh("key:p")) root.togglePause() }
        else if (k === "r") { if (root.page === "wifi" && root.fresh("key:r")) root.scan() }
        // Backspace goes back out of a detail, or to the route, and never
        // closes the panel.
        else if (t === "\b") { if (root.fresh("key:bs")) root.goBack() }
        else if (root.carrier && root.fresh("key:" + k)) tabs.handleText(t)
      }

      // Holds the keyboard focus: sees every key before the catcher (its
      // parent) and lets it through, noting whether it is an auto-repeat. It
      // takes the focus back if a control under the pointer took it, except
      // while the passphrase field, or a field of the watchdog page, has it.
      Item {
        id: keyGate
        focus: true
        Keys.onPressed: function(event) { root.noteKey(event); event.accepted = false }
        onActiveFocusChanged: if (!activeFocus) Qt.callLater(keyGate.retakeFocus)
        function retakeFocus() {
          if (root.opened && root.passwordFor === "" && !root.wdEditing && keyGate.Window.active && !keyGate.activeFocus) keyGate.forceActiveFocus()
        }
      }

      PowerOn {
        objectName: "squelchPowerOn"
        anchors.fill: parent
        active: root.opened

        Frame {
          id: frame
          width: parent.width
          height: parent.height
          title: root.t("frame.title")
          padding: Commons.Style.spacing.lg

          Item {
            id: body
            width: parent.width
            height: parent.height
            implicitWidth: Commons.Style.space(200)
            implicitHeight: (root.carrier ? head.implicitHeight + Commons.Style.spacing.lg + pageView.height : noCarrier.implicitHeight)
              + Commons.Style.spacing.lg + keys.implicitHeight

            // The most a page shows before it scrolls.
            readonly property real pageMax: Math.max(Commons.Style.space(220),
              Math.min(Commons.Style.space(520), (popup.availableCardHeight || 900) - head.implicitHeight - Commons.Style.space(120)))

            Column {
              id: head
              visible: root.carrier
              width: parent.width
              spacing: Commons.Style.spacing.sm

              Glance {
                id: glance
                objectName: "squelchGlance"
                width: head.width
                headline: root.headlineInfo.text
                alarm: root.headlineInfo.alarm
                checked: Model.glanceCaption(root.view)
                alerts: root.alerts.map(function(a) { return { level: a.level, text: root.say(a.word), page: a.page } })
                calmText: root.t("glance.calm")
                moreText: root.t("glance.more")
                stripValue: root.barState.value
                stripState: root.barState.state
                working: root.barState.working
                live: root.opened
                onAlertClicked: function(a) { root.setPage(a.page, true) }
              }

              Item { width: 1; height: Commons.Style.spacing.xs }
              Rule { width: head.width }

              // Pages: ROUTE · WI-FI · DNS · WATCHDOG (←→ or 1-4).
              PageTabs {
                id: tabs
                pages: root.pageList
                labels: root.pageList.map(function(p) { return root.t("page." + p) })
                current: root.page
                onPicked: function(p) { root.setPage(p, false) }
              }
            }

            Flickable {
              id: pageView
              // ensureCursorVisible scrolls the nearest of these.
              readonly property bool cursorScroll: true
              visible: root.carrier
              y: head.height + Commons.Style.spacing.lg
              width: parent.width
              height: Math.min(contentHeight, body.pageMax)
              contentWidth: width
              contentHeight: pageLoader.item ? pageLoader.item.implicitHeight : 0
              clip: true
              boundsBehavior: Flickable.StopAtBounds
              interactive: contentHeight > height
              onContentHeightChanged: returnToBounds()

              Loader {
                id: pageLoader
                objectName: "squelchPage"
                width: pageView.width
                active: root.carrier
                sourceComponent: {
                  if (root.page === "watchdog") {
                    if (root.wdTicket !== null) return root.wdTicket.kind === "device" ? devicePage : alertPage
                    return watchdogPage
                  }
                  return root.page === "wifi" ? wifiPage : (root.page === "dns" ? dnsPage : routePage)
                }
              }
            }

            NoCarrier {
              id: noCarrier
              objectName: "squelchNoCarrier"
              visible: !root.carrier
              width: parent.width
              message: root.t("nocarrier.message")
              actionText: root.t("nocarrier.action")
              live: root.opened && !root.carrier
              onFix: root.restartBackend()
            }

            KeyLine {
              id: keys
              objectName: "squelchKeyLine"
              anchors.bottom: parent.bottom
              width: parent.width
              keys: root.keyLineKeys
            }
          }
        }
      }
    }
  }

  Component { id: routePage; RoutePage { hub: root } }
  Component { id: wifiPage; WifiPage { hub: root } }
  Component { id: dnsPage; DnsPage { hub: root } }
  Component { id: watchdogPage; WatchdogPage { hub: root } }
  Component { id: devicePage; DevicePage { hub: root } }
  Component { id: alertPage; AlertPage { hub: root } }
}
