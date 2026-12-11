"use strict"
// The Phosphor panel's model: the pages, the glance (block headline and
// attention rows), the bar strip, the flat cursor that ↑↓ walks, the pages'
// stops, and the destructive stops that ask twice.
const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("fs")
const path = require("path")
const { Model, view, state, NOW_S, NOW_MS } = require("./helpers.js")

const CATALOG = JSON.parse(fs.readFileSync(path.join(__dirname, "..", "i18n", "en.json"), "utf8"))
const ALL = ["healthy", "paused", "degraded", "fallback", "bypassed", "ethernet-bypassed", "unreachable",
  "unreachable-armed", "none", "custom", "unconfigured", "unknown", "offline", "radio-off", "portal", "api-auth",
  "leaks", "partial", "markup", "not-blocking", "slow-gateway", "ethernet", "dbm", "watchdog-rest", "watchdog-calm",
  "watchdog-arp", "watchdog-n30", "watchdog-mode"]
const down = () => Model.effective(state("healthy"), Model.emptyPending(), 0, NOW_MS, true)
const ids = (rows) => rows.map((r) => r.id)
const rowsOf = (name, ctx, pend) => Model.focusRows(view(name, pend), ctx, pend)

// ---- pages ------------------------------------------------------------------

test("pages: route, Wi-Fi and DNS, and the watchdog only when the Pi-hole has one", () => {
  assert.deepEqual(Model.pageList(view("healthy")), ["route", "wifi", "dns"])
  assert.deepEqual(Model.pageList(view("watchdog-rest")), ["route", "wifi", "dns", "watchdog"])
  assert.deepEqual(Model.pageList(down()), ["route", "wifi", "dns"])
})

test("every opening starts on the route, except offline, which starts on the Wi-Fi list (SQ-2)", () => {
  assert.equal(Model.firstPage(view("healthy")), "route")
  assert.equal(Model.firstPage(view("ethernet")), "route")
  assert.equal(Model.firstPage(view("offline")), "wifi")
  assert.equal(Model.firstPage(view("radio-off")), "wifi")
  assert.equal(Model.firstPage(down()), "route", "no backend: NO CARRIER, not a list it cannot fill")
})

test("old view names still open their page: main is the route", () => {
  assert.equal(Model.pageName("main"), "route")
  assert.equal(Model.pageName("route"), "route")
  assert.equal(Model.pageName("wifi"), "wifi")
  assert.equal(Model.pageName("dns"), "dns")
  assert.equal(Model.pageName("watchdog"), "watchdog")
  assert.equal(Model.pageName("eq"), "")
})

test("entering the Wi-Fi page scans if stale; nothing else scans, and staying put runs nothing", () => {
  assert.deepEqual(Model.pageEffects("route", "wifi"), [{ run: "scan", ifStaleS: 60 }])
  assert.deepEqual(Model.pageEffects("dns", "wifi"), [{ run: "scan", ifStaleS: 60 }])
  assert.deepEqual(Model.pageEffects("wifi", "wifi"), [])
  assert.deepEqual(Model.pageEffects("route", "dns"), [])
  assert.deepEqual(Model.pageEffects("wifi", "watchdog"), [])
  assert.deepEqual(Model.pageEffects("", "route"), [], "opening the panel on the route never scans")
})

test("opening the panel on the Wi-Fi list (offline) does not scan either: the radio is touched only on request", () => {
  assert.deepEqual(Model.pageEffects("", "wifi"), [])
})

// ---- the headline -----------------------------------------------------------

test("the headline names the line DNS is patched to, in letters the block font has", () => {
  const allowed = /^[0-9ACEIKNOPRSTU/. ]*$/
  for (const n of ALL) {
    const h = Model.headline(view(n), NOW_S)
    assert.match(h.text, allowed, n + ": " + h.text)
    assert.ok(h.text.length > 0 && h.text.length <= 8, n + ": " + h.text)
  }
  assert.deepEqual(Model.headline(view("healthy"), NOW_S), { text: "PI .153", alarm: false })
  assert.deepEqual(Model.headline(view("watchdog-rest"), NOW_S), { text: "PI .2", alarm: false })
  assert.deepEqual(Model.headline(view("degraded"), NOW_S), { text: "PI .153", alarm: false })
  assert.deepEqual(Model.headline(view("paused"), NOW_S), { text: "PAUSE", alarm: false })
  assert.deepEqual(Model.headline(view("unreachable"), NOW_S), { text: "PI .153", alarm: true })
  assert.deepEqual(Model.headline(view("bypassed"), NOW_S), { text: "PI .153", alarm: true })
  assert.deepEqual(Model.headline(view("ethernet-bypassed"), NOW_S), { text: "NOT PI", alarm: true })
  assert.deepEqual(Model.headline(view("fallback"), NOW_S), { text: "NOT PI", alarm: false })
  assert.deepEqual(Model.headline(view("none"), NOW_S), { text: "NONE", alarm: true })
  assert.deepEqual(Model.headline(view("unconfigured"), NOW_S), { text: "AUTO", alarm: false })
  assert.deepEqual(Model.headline(view("offline"), NOW_S), { text: "NO NET", alarm: false })
  assert.deepEqual(Model.headline(view("radio-off"), NOW_S), { text: "NO NET", alarm: false })
  assert.deepEqual(Model.headline(view("unknown"), NOW_S), { text: "...", alarm: false })
})

test("a custom resolver is named when it fits, else NOT PI", () => {
  const v = view("custom")
  const short = Model.headline(v, NOW_S).text
  assert.ok(short === "NOT PI" || /^[0-9.]{1,8}$/.test(short), short)
  const nine = JSON.parse(JSON.stringify(v))
  nine.dns.servers = [{ addr: "9.9.9.9", role: "public", current: true }]
  assert.equal(Model.headline(nine, NOW_S).text, "9.9.9.9")
  nine.dns.servers = [{ addr: "208.67.222.222", role: "public", current: true }]
  assert.equal(Model.headline(nine, NOW_S).text, "NOT PI")
})

test("a Pi-hole with no IPv4 address is just PI", () => {
  const v = JSON.parse(JSON.stringify(view("healthy")))
  v.pihole.address = "pi.hole"
  assert.equal(Model.headline(v, NOW_S).text, "PI")
})

// ---- the attention rows -----------------------------------------------------

function alerts(name, pend) { return Model.glanceAlerts(view(name, pend), NOW_S, pend) }
function codes(list) { return list.map((a) => a.level + ":" + a.word.key) }

test("all quiet: a healthy Pi-hole raises nothing", () => {
  assert.deepEqual(alerts("healthy"), [])
  assert.deepEqual(alerts("dbm"), [])
  assert.deepEqual(alerts("ethernet"), [])
})

test("each alert is a fault, a warn or a note, says its words by catalog key and names the page it opens", () => {
  for (const n of ALL) {
    for (const a of alerts(n)) {
      assert.ok(["fault", "warn", "note"].includes(a.level), n + " " + a.level)
      assert.ok(a.word.key in CATALOG, n + ": missing " + a.word.key)
      const want = (String(CATALOG[a.word.key]).match(/%\d/g) || []).length
      assert.equal(a.word.args.length, want, n + " " + a.word.key)
      assert.ok(["route", "wifi", "dns", "watchdog"].includes(a.page), n + " " + a.page)
    }
  }
})

test("faults: a portal, a Pi-hole that does not answer, a bypass, no DNS", () => {
  assert.deepEqual(codes(alerts("portal")), ["fault:glance.portal"])
  assert.equal(alerts("portal")[0].page, "route")
  assert.deepEqual(codes(alerts("unreachable")), ["fault:glance.unreachable"])
  assert.equal(alerts("unreachable")[0].page, "dns")
  assert.deepEqual(codes(alerts("bypassed")), ["fault:glance.bypassed"])
  assert.deepEqual(codes(alerts("none")), ["fault:glance.none"])
})

test("an armed failover says when it moves DNS", () => {
  const a = alerts("unreachable-armed")
  assert.equal(a[0].word.key === "glance.failoverIn" || a[0].word.key === "glance.failingOver", true, a[0].word.key)
  assert.equal(a[0].level, "fault")
})

test("warns: paused with the time left, degraded, failover, sign-in, a Pi-hole that is not blocking, leaks", () => {
  const p = alerts("paused")
  assert.deepEqual(codes(p), ["warn:glance.paused"])
  assert.match(String(p[0].word.args[0]), /^\d+:\d\d$/)
  assert.deepEqual(codes(alerts("degraded")), ["warn:glance.degraded"])
  assert.deepEqual(codes(alerts("fallback")), ["warn:glance.fallback.router"])
  assert.deepEqual(codes(alerts("api-auth")), ["warn:glance.signIn"])
  assert.deepEqual(codes(alerts("not-blocking")), ["warn:glance.notBlocking"])
  assert.deepEqual(codes(alerts("leaks")), ["warn:glance.leaks"])
  assert.equal(alerts("leaks")[0].page, "dns")
  assert.deepEqual(codes(alerts("slow-gateway")), ["note:glance.gatewaySlow"])
})

test("notes: offline points at the Wi-Fi list; no Pi-hole set up points at setup", () => {
  assert.deepEqual(codes(alerts("offline")), ["note:glance.offline"])
  assert.equal(alerts("offline")[0].page, "wifi")
  assert.deepEqual(codes(alerts("radio-off")), ["note:glance.wifiOff"])
  assert.deepEqual(codes(alerts("unconfigured")), ["note:glance.setup"])
})

test("the watchdog's calls are one row, at the level of the worst, opening the watchdog", () => {
  const a = alerts("watchdog-rest").filter((x) => x.page === "watchdog")
  assert.equal(a.length, 1)
  assert.ok(["fault", "warn"].includes(a[0].level))
  assert.equal(a[0].word.key, "glance.calls")
  assert.equal(alerts("watchdog-calm").filter((x) => x.page === "watchdog").length, 0)
})

test("a certificate that changed is a warn on the DNS page", () => {
  const v = JSON.parse(JSON.stringify(view("healthy")))
  v.pihole.tlsMismatch = true
  assert.ok(codes(Model.glanceAlerts(v, NOW_S)).includes("warn:glance.tls"))
})

test("no backend: nothing to say; NO CARRIER says it", () => {
  assert.deepEqual(Model.glanceAlerts(down(), NOW_S), [])
})

// ---- the bar strip ----------------------------------------------------------

test("the bar strip: Wi-Fi signal lit, a wire full, offline dark", () => {
  assert.deepEqual(Model.barStrip(view("healthy"), Model.emptyPending(), NOW_S), { value: 0.72, state: "", working: false, alarm: false })
  assert.equal(Model.barStrip(view("ethernet"), Model.emptyPending(), NOW_S).value, 1)
  assert.equal(Model.barStrip(view("offline"), Model.emptyPending(), NOW_S).value, 0)
})

test("the strip takes the worst warn or fault; notes never colour it", () => {
  assert.equal(Model.barStrip(view("paused"), Model.emptyPending(), NOW_S).state, "warn", "a pause shows on the bar (finding 19)")
  assert.equal(Model.barStrip(view("unreachable"), Model.emptyPending(), NOW_S).state, "fault")
  assert.equal(Model.barStrip(view("offline"), Model.emptyPending(), NOW_S).state, "", "offline is a note")
  assert.equal(Model.barStrip(view("unconfigured"), Model.emptyPending(), NOW_S).state, "")
  assert.equal(Model.barStrip(view("slow-gateway"), Model.emptyPending(), NOW_S).state, "")
})

test("the label turns fault for what the old icon coloured urgent: portal, limited, unreachable, bypassed", () => {
  for (const n of ["portal", "unreachable", "bypassed", "ethernet-bypassed"]) {
    assert.equal(Model.barStrip(view(n), Model.emptyPending(), NOW_S).alarm, true, n)
  }
  for (const n of ["healthy", "paused", "fallback", "offline"]) {
    assert.equal(Model.barStrip(view(n), Model.emptyPending(), NOW_S).alarm, false, n)
  }
})

test("the strip sweeps while something waits on the backend: a DNS change, a connect, a scan, a pause", () => {
  const p = (patch) => Model.withPending(Model.emptyPending(), patch, NOW_MS)
  assert.equal(Model.barStrip(view("healthy"), p({ dns: "auto" }), NOW_S).working, true)
  assert.equal(Model.barStrip(view("healthy"), p({ connectId: "/x" }), NOW_S).working, true)
  assert.equal(Model.barStrip(view("healthy"), p({ scanUntilMs: NOW_MS + 4000 }), NOW_S).working, true)
  assert.equal(Model.barStrip(view("healthy"), Model.emptyPending(), NOW_S).working, false)
})

test("no backend: the strip is a fault at rest, and the label too", () => {
  const s = Model.barStrip(down(), Model.emptyPending(), NOW_S)
  assert.equal(s.state, "fault")
  assert.equal(s.alarm, true)
  assert.equal(s.value, 0)
})

test("the bar's tooltip says a pause, with the time left", () => {
  assert.equal(Model.barTip(view("paused")), "paused")
  assert.equal(Model.barTip(view("healthy")), "")
})

// ---- the flat cursor --------------------------------------------------------

test("↑↓ walk every stop in reading order, item by item, and stop at the ends", () => {
  const rows = [{ id: "a", items: ["x", "y"] }, { id: "b", items: ["z"] }, { id: "c", items: ["p", "q", "r"] }]
  let c = { row: "a", item: 0 }
  const seen = []
  for (let i = 0; i < 8; i++) { seen.push(c.row + "/" + c.item); c = Model.stepFocus(rows, c, 1) }
  assert.deepEqual(seen.slice(0, 6), ["a/0", "a/1", "b/0", "c/0", "c/1", "c/2"])
  assert.deepEqual(c, { row: "c", item: 2 }, "stops at the bottom")
  assert.deepEqual(Model.stepFocus(rows, { row: "a", item: 0 }, -1), { row: "a", item: 0 }, "stops at the top")
  assert.deepEqual(Model.stepFocus(rows, { row: "c", item: 0 }, -1), { row: "b", item: 0 })
  assert.deepEqual(Model.stepFocus(rows, { row: "gone", item: 0 }, 1), { row: "a", item: 0 }, "a lost cursor starts over")
})

// ---- the pages' stops -------------------------------------------------------

test("route page: the route's nodes, the hero's one action, a portal's sign-in, Pause, the address", () => {
  assert.deepEqual(ids(rowsOf("healthy", { view: "route" })), ["route", "pause", "ip"])
  assert.deepEqual(rowsOf("healthy", { view: "route" })[0].items, ["ap", "ph", "up"])
  assert.deepEqual(ids(rowsOf("healthy", { view: "main" })), ["route", "pause", "ip"], "main is the route")
  assert.deepEqual(ids(rowsOf("bypassed", { view: "route" })), ["route", "hero", "pause", "ip"])
  assert.deepEqual(ids(rowsOf("portal", { view: "route" })), ["route", "portal", "pause", "ip"])
  assert.deepEqual(ids(rowsOf("offline", { view: "route" })), ["route", "pause", "ip"])
  assert.equal(ids(Model.focusRows(down(), { view: "route" })).includes("route"), false)
})

test("Wi-Fi page: the radio, the card's actions, Scan, then one stop per nearby network", () => {
  const rows = rowsOf("healthy", { view: "wifi" })
  assert.deepEqual(ids(rows), ["radio", "card", "scan", "net:0", "net:1", "net:2", "net:3", "net:4"])
  assert.deepEqual(rows[1].items, ["disconnect", "qr", "speed"])
  assert.deepEqual(ids(rowsOf("radio-off", { view: "wifi" })), ["radio", "scan"])
  assert.deepEqual(rowsOf("ethernet", { view: "wifi" })[1].items, ["speed"], "a wire: a speed test, no Disconnect, no QR")
})

test("DNS page: the two choices, the confirm under them, bypass, one stop per profile, Pin all, Admin", () => {
  assert.deepEqual(ids(rowsOf("healthy", { view: "dns" })), ["choice:pihole", "choice:auto", "admin"])
  assert.deepEqual(ids(rowsOf("leaks", { view: "dns" })), ["choice:pihole", "choice:auto", "leak:0", "leak:1", "pinall", "admin"])
  assert.deepEqual(ids(rowsOf("bypassed", { view: "dns" })), ["choice:pihole", "choice:auto", "bypass", "admin"])
  const c = rowsOf("custom", { view: "dns", confirm: true })
  assert.deepEqual(ids(c).slice(0, 3), ["choice:pihole", "choice:auto", "confirm"])
  assert.deepEqual(c[2].items, ["replace", "cancel"])
})

test("the cursor's first stop is never a connection change, a resolver switch or a forget", () => {
  for (const n of ALL) {
    for (const page of ["route", "wifi", "dns", "watchdog"]) {
      const rows = rowsOf(n, { view: page })
      const c = Model.initialCursor(rows, page)
      assert.ok(Model.rowIndex(rows, c.row) >= 0, n + " " + page)
      assert.notEqual(c.row, "radio", n + " " + page)
      assert.notEqual(c.row, "card", n + " " + page)
      assert.equal(c.row.indexOf("net:"), -1, n + " " + page)
      assert.notEqual(c.row, "queue", n + " " + page)
      assert.notEqual(c.row, "pin", n + " " + page)
    }
    assert.equal(Model.initialCursor(rowsOf(n, { view: "wifi" }), "wifi").row, "scan", n)
  }
  assert.deepEqual(Model.initialCursor(rowsOf("healthy", { view: "route" }), "route"), { row: "route", item: 0 })
})

test("a confirm that opens takes the cursor, on Cancel (finding 10)", () => {
  const rows = rowsOf("healthy", { view: "dns", confirm: true })
  assert.deepEqual(Model.confirmCursor(rows), { row: "confirm", item: 1 })
  assert.equal(Model.confirmCursor(rowsOf("healthy", { view: "dns" })), null)
})

// ---- the watchdog page: a list ----------------------------------------------

const wd = (name, extra) => Model.focusRows(view(name), Object.assign({ view: "watchdog", order: Model.holdOrder([], view(name).watchdog.bay.jacks), nowS: NOW_S }, extra || {}))

test("watchdog page: Dismiss all and the alerts, one stop per device in the held order, the default, the PIN", () => {
  const v = view("watchdog-rest")
  const order = Model.holdOrder([], v.watchdog.bay.jacks)
  const rows = wd("watchdog-rest")
  const want = ["queue"].concat(v.watchdog.bay.calls.map((c) => "call:" + c.id), order.map((m) => "dev:" + m), ["normal", "pin"])
  assert.deepEqual(ids(rows), want)
  assert.deepEqual(ids(wd("watchdog-calm")).filter((id) => id === "queue" || id.indexOf("call:") === 0), [])
  assert.equal(ids(wd("watchdog-n30")).filter((id) => id.indexOf("dev:") === 0).length, 30, "every device, no pager")
  assert.deepEqual(ids(wd("watchdog-rest", { flip: true })).slice(-3), ["normal", "flip", "pin"])
  assert.deepEqual(wd("watchdog-rest", { pinOpen: true }).slice(-1)[0].items, ["set", "cancel"])
})

test("watchdog detail: a device's label, ads, the timer and its one action; an alert's actions", () => {
  const v = view("watchdog-rest")
  const blocked = v.watchdog.bay.jacks.filter((j) => j.patch === "blocked" && !j.offline && j.known)[0]
  const rows = wd("watchdog-rest", { ticket: { kind: "device", mac: blocked.mac } })
  assert.deepEqual(ids(rows), ["label", "patch", "gate", "tactions"])
  assert.deepEqual(rows[3].items, ["forget"], "Esc and ‹ close it: no Close stop")
  const call = v.watchdog.bay.calls[0]
  const a = wd("watchdog-rest", { ticket: { kind: "alert", alertId: call.id } })
  assert.deepEqual(ids(a), ["tactions"])
  assert.equal(a[0].items[0], "dismiss")
})

test("the watchdog page's first stop is an alert or a device, never Dismiss all; a device's is its label", () => {
  assert.equal(Model.initialCursor(wd("watchdog-rest"), "watchdog").row.indexOf("call:"), 0)
  assert.equal(Model.initialCursor(wd("watchdog-calm"), "watchdog").row.indexOf("dev:"), 0)
  const mac = view("watchdog-rest").watchdog.bay.jacks[0].mac
  assert.deepEqual(Model.initialCursor(wd("watchdog-rest", { ticket: { kind: "device", mac: mac } }), "watchdog"), { row: "label", item: 0 })
})

// ---- asking twice -----------------------------------------------------------

test("Dismiss all, Forget device and Clear PIN ask twice (finding 11); nothing else does", () => {
  assert.equal(Model.armKey("queue", "dismissall", "aa"), "dismissall")
  assert.equal(Model.armKey("tactions", "forget", "aa:bb"), "forget:aa:bb")
  assert.equal(Model.armKey("pin", "clear", ""), "clearpin")
  assert.equal(Model.armKey("tactions", "dismiss", "aa"), "")
  assert.equal(Model.armKey("patch", "pass", "aa"), "")
  assert.equal(Model.armKey("pause", "pause", ""), "")
})

test("Esc steps back: an armed question, the confirm, the passphrase, the PIN, the flip, a detail, then close", () => {
  assert.equal(Model.escapeStep({ armed: true, confirm: true, view: "wifi" }), "disarm")
  assert.equal(Model.escapeStep({ asked: true, ticket: true }), "unask")
  assert.equal(Model.escapeStep({ confirm: true, password: true }), "confirm")
  assert.equal(Model.escapeStep({ password: true }), "password")
  assert.equal(Model.escapeStep({ pin: true, ticket: true }), "pin")
  assert.equal(Model.escapeStep({ flip: true }), "flip")
  assert.equal(Model.escapeStep({ ticket: true, view: "watchdog" }), "ticket")
  assert.equal(Model.escapeStep({ view: "dns" }), "close", "pages are the top level: Esc closes")
  assert.equal(Model.escapeStep({}), "close")
})

test("glanceCaption names the network in use, cut to fit", () => {
  const healthy = view("healthy")
  assert.ok(healthy.link.ssid.length > 0 && healthy.link.ssid.length <= 18)
  assert.equal(Model.glanceCaption(healthy), healthy.link.ssid)
  const long = view("healthy"); long.link.ssid = "A very long network name indeed"
  assert.equal(Model.glanceCaption(long), "A very long netwo…")
  assert.equal(Model.glanceCaption(view("offline")), "")
  assert.equal(Model.glanceCaption(down()), "")
})

test("nodeGlyph maps route names to glyphs", () => {
  assert.equal(Model.nodeGlyph("wire"), Model.GLYPH.ethernet)
  assert.equal(Model.nodeGlyph("ghost"), Model.GLYPH.plus)
  assert.equal(Model.nodeGlyph("earth"), Model.GLYPH.earth)
  assert.equal(Model.nodeGlyph("wifi"), Model.GLYPH.resolver)
  assert.equal(Model.nodeGlyph("nope"), Model.GLYPH.resolver)
})

test("sayWord takes array-like args: a Repeater's modelData hands them over as a list that is not an Array", () => {
  const listLike = { length: 1, 0: "4:32" }
  assert.equal(Model.sayWord({ key: "route.paused", args: listLike }, () => "paused %1"), "paused 4:32")
  assert.equal(Model.sayWord({ key: "route.paused", args: ["4:32"] }, () => "paused %1"), "paused 4:32")
  assert.equal(Model.sayWord({ key: "route.paused", args: null }, () => "paused %1"), "paused %1")
})
