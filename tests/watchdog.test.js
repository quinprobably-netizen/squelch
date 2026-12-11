"use strict"
// The watchdog tab's data and navigation (Model.normalizeWatchdog, the route's
// doors, holdOrder, bayLayout, the gate clock, argvWatchdog, focusRows, Esc),
// over the golden fixtures tests/fixtures/watchdog-{rest,n30,arp,calm,mode}.json
// that `squelch watch` would stream (backend/src/bayfix.rs writes them).
const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("fs")
const path = require("path")
const { Model, view, state, raw, NOW_MS, NOW_S, BIN } = require("./helpers.js")

const FIXTURES = ["rest", "n30", "arp", "calm", "mode"]
const wd = (n) => state("watchdog-" + n).watchdog
const mac = (n) => "02:00:00:00:" + ((n >> 8) & 255).toString(16).padStart(2, "0") + ":" + (n & 255).toString(16).padStart(2, "0")
const ids = (rows) => rows.map((r) => r.id)
const row = (rows, id) => rows.find((r) => r.id === id)
const jackOf = (n, tail) => wd(n).bay.jacks.find((j) => j.tail === tail)
const node = (r, id) => r.nodes.find((x) => x.id === id)

// A fixture's raw JSON changed by `edit`, as the view the panel draws.
function edited(name, edit) {
  const r = raw("watchdog-" + name)
  edit(r)
  return Model.effective(Model.normalizeState(r), Model.emptyPending(), NOW_MS, NOW_MS)
}
// The rows the watchdog page has for a fixture with a ticket, flip, pin.
function rowsOf(v, ctx) {
  const c = Object.assign({ view: "watchdog", flip: false, ticket: null, pinOpen: false }, ctx || {})
  c.order = Model.holdOrder([], v.watchdog.bay.jacks)
  return Model.focusRows(v, c)
}

// ---- the fixtures are what the public repo may hold ------------------------

test("the golden fixtures use only the documentation range, 02:00:00:… MACs and the Quad9 upstream", () => {
  for (const n of FIXTURES) {
    const text = fs.readFileSync(path.join(__dirname, "fixtures", "watchdog-" + n + ".json"), "utf8")
    for (const a of text.match(/\b\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3}\b/g)) {
      assert.ok(a.indexOf("192.0.2.") === 0 || a === "9.9.9.9", n + ": " + a)
    }
    for (const m of text.match(/\b[0-9a-f]{2}(:[0-9a-f]{2}){5}\b/g) || []) assert.ok(m.indexOf("02:00:00:") === 0, n + ": " + m)
  }
  const r = raw("watchdog-rest")
  assert.equal(r.link.ip4, "192.0.2.10", "this PC is the board's ·10")
  assert.equal(r.link.gateway, "192.0.2.1")
  assert.equal(r.pihole.address, "192.0.2.2", "qbp is the board's ·2")
  assert.equal(r.pihole.adminUrl, "https://192.0.2.2/admin/")
})

test("mode: only This PC and the Work laptop are cords to blocked; nothing is a ninth, offline jack", () => {
  const jacks = wd("mode").bay.jacks
  assert.equal(jacks.length, 8)
  assert.deepEqual(jacks.filter((j) => j.cord).map((j) => j.tail), ["·10", "·12"])
  assert.equal(jacks.some((j) => j.offline), false)
})

// ---- normalisation ---------------------------------------------------------

test("an empty state has an empty watchdog: status unknown, no jacks, no calls, five dark lamps", () => {
  const w = Model.emptyState().watchdog
  assert.equal(w.status, "unknown")
  assert.deepEqual(w.alerts, [])
  assert.deepEqual(w.devices, [])
  assert.deepEqual(w.bay.jacks, [])
  assert.deepEqual(w.bay.calls, [])
  assert.deepEqual(w.bay.lamps.map((l) => l.kind), ["threat", "new_device", "arp_spoof", "rebind", "lookups"])
  assert.ok(w.bay.lamps.every((l) => l.count === 0 && l.tone === "" && l.alertId === null))
  assert.deepEqual([w.rev, w.polledAt, w.devicesAt, w.knownCount, w.bay.flipCount, w.bay.quietSince], [0, 0, 0, 0, 0, 0])
  assert.equal(w.exemptDefault, false)
  assert.equal(w.pinSet, false)
  assert.equal(Model.normalizeState({ watchdog: "no" }).watchdog.status, "unknown")
  assert.equal(Model.normalizeState({ watchdog: [] }).watchdog.bay.jacks.length, 0)
  assert.equal(state("healthy").watchdog.status, "unknown", "a state with no watchdog key")
})

test("every golden fixture normalises with its jacks, lamps and calls intact", () => {
  for (const n of FIXTURES) {
    const w = wd(n)
    const r = raw("watchdog-" + n).watchdog
    assert.equal(w.status, "ok", n)
    assert.equal(w.bay.jacks.length, r.bay.jacks.length, n)
    assert.deepEqual(w.bay.jacks, r.bay.jacks, n + ": a valid jack is kept as it is")
    assert.deepEqual(w.bay.lamps, r.bay.lamps, n)
    assert.deepEqual(w.bay.calls, r.bay.calls, n)
    assert.deepEqual(w.alerts, r.alerts, n)
    assert.deepEqual(w.devices, r.devices, n)
    assert.equal(w.bay.flipCount, r.bay.flipCount, n)
    assert.equal(w.bay.quietSince, r.bay.quietSince, n)
    for (const k of ["rev", "suppressed", "unacked", "knownList", "knownCount", "pushedAt", "pushError", "polledAt", "exemptDefault", "exemptDefaultOnPi", "pinSet", "devicesAt"]) {
      assert.deepEqual(w[k], r[k], n + " " + k)
    }
  }
  assert.equal(wd("rest").bay.jacks.length, 8)
  assert.equal(wd("n30").bay.jacks.length, 30)
  assert.equal(wd("n30").devices.length, 28, "the devices the Pi reports; two jacks are offline")
  assert.equal(wd("mode").exemptDefault, true)
  assert.equal(wd("calm").bay.calls.length, 0)
})

test("a jack's gate, lamp and wiring come through as the backend worked them out", () => {
  const phone = jackOf("rest", "·23")
  assert.equal(phone.gateUntil, NOW_S + 872)
  assert.deepEqual([phone.patch, phone.row, phone.cord], ["blocked", "blocked", false])
  const tv = jackOf("rest", "·40")
  assert.deepEqual([tv.patch, tv.row, tv.cord, tv.lamp, tv.alertId, tv.rank], ["pass", "pass", true, "high", 1, 0])
  assert.deepEqual(tv.strip, ["Living", "room TV"])
  const fresh = jackOf("rest", "·216")
  assert.deepEqual([fresh.isNew, fresh.known, fresh.lamp, fresh.alertId, fresh.name, fresh.strip], [true, false, "warn", 2, "", []])
  assert.equal(jackOf("n30", ":0f").offline, true)
  assert.equal(jackOf("n30", ":0f").ip, "")
  assert.equal(jackOf("n30", "·31").patch, "fixed")
})

test("hostile input: enums, numbers, strings, ids and MACs are checked, and nothing unknown is kept", () => {
  const evil = {
    watchdog: {
      status: "owned", rev: -5, suppressed: "7", unacked: 1e99, knownList: "everything",
      alerts: [
        { id: 1, key: "a1b2c3d400000001", kind: "bea\u0007con", severity: "catastrophic", title: "T\u202eitle", client: "192.0.2.5; reboot", subject: "x".repeat(900), count: -3, acked: "yes", extra: "<b>" },
        { id: "2", key: "a1b2c3d400000002", kind: "threat" },
        { id: 3, key: "NOT-HEX-KEY-0000", kind: "threat" },
        { id: 4, key: "a1b2c3d400000004", kind: "" },
        { id: 5, key: "a1b2c3d400000005", kind: "dga", client: "192.0.2.9" },
        { id: 5, key: "a1b2c3d400000006", kind: "dga" },
        7, null, "x"
      ],
      devices: [{ mac: "02:00:00:00:00:01", ipv4: ["192.0.2.1", "999.1.1.1", "x", "1.2.3.4", "1.2.3.5", "1.2.3.6", "1.2.3.7"], hostname: "h\u0000" + "n".repeat(200), label: "l".repeat(200) },
        { mac: "02:00:00:00:00:ZZ" }, { mac: "02-00-00-00-00-01" }, { mac: "02:00:00:00:00:01" }],
      bay: {
        jacks: [
          { mac: "02:00:00:00:00:0a", ip: "192.0.2.10", tail: "<script>", hostname: "ho\u001bst", name: "N".repeat(200), strip: ["abc", "def", "ghi", 7, "x".repeat(40)],
            known: 1, isNew: "true", offline: "no", patch: "root", row: "sideways", cord: "yes", gateUntil: "soon", lamp: "red", alertId: "1", rank: 9, firstUnix: -1, lastUnix: 1e30, evil: true },
          { mac: "02:00:00:00:00:0A" }, { mac: "nope" }, { mac: 5 }, null, "str",
          { mac: "02:00:00:00:00:0b", ip: "not-an-ip", strip: "abc", gateUntil: 0, offline: true },
          { mac: "02:00:00:00:00:0a", name: "duplicate" }
        ],
        lamps: [
          { kind: "rebind", count: 3, tone: "high", alertId: 4 },
          { kind: "bogus", count: 9, tone: "high", alertId: 1 },
          { kind: "threat", count: "x", tone: "red", alertId: -2 },
          { kind: "rebind", count: 1, tone: "", alertId: null }
        ],
        calls: [
          { id: 1, key: "a1b2c3d400000001", kind: "threat", lamp: "weird", severity: "high", tone: "loud", mac: "02:00:00:00:00:ZZ", relatedMac: "Q", subject: "s\u0000" + "x".repeat(400), count: 2, lastUnix: 10 },
          { id: 2, key: "bad", kind: "threat" },
          { id: 3, key: "a1b2c3d400000003", kind: "dga", severity: "warn", lastUnix: 20 },
          { id: 3, key: "a1b2c3d400000009", kind: "dga", lastUnix: 99 },
          { id: 4, key: "a1b2c3d400000004", kind: "mystery", severity: "info", lastUnix: 20 }
        ],
        flipCount: -1, quietSince: "x"
      }
    }
  }
  const w = Model.normalizeState(evil).watchdog
  assert.deepEqual([w.status, w.rev, w.suppressed, w.unacked, w.knownList], ["unknown", 0, 7, 999999, ""])
  assert.deepEqual(w.alerts.map((a) => a.id), [1, 5], "no usable id, key or kind: dropped; a repeated id: the first")
  const a = w.alerts[0]
  assert.deepEqual([a.kind, a.severity, a.title, a.client, a.count, a.acked], ["beacon", "info", "Title", null, 0, false])
  assert.equal(a.subject.length, 255)
  assert.equal(w.alerts[1].client, "192.0.2.9")
  assert.equal(Object.keys(a).includes("extra"), false, "unknown fields are not carried")
  assert.equal(w.devices.length, 1, "bad and repeated MACs are dropped")
  assert.deepEqual(w.devices[0].ipv4, ["192.0.2.1", "1.2.3.4", "1.2.3.5", "1.2.3.6"], "at most four addresses, each a dotted quad")
  assert.equal(w.devices[0].hostname.length, 64)
  assert.equal(w.devices[0].label.length, 64)
  assert.equal(w.devices[0].hostname.indexOf("\u0000"), -1)
  assert.deepEqual(w.bay.jacks.map((j) => j.mac), ["02:00:00:00:00:0a", "02:00:00:00:00:0b"])
  const j = w.bay.jacks[0]
  assert.equal(j.tail, "·10", "a bad tail is worked out from the address")
  assert.equal(j.hostname, "host")
  assert.equal(j.name.length, 64)
  assert.deepEqual(j.strip, ["abc", "def"], "at most two lines")
  assert.deepEqual([j.known, j.isNew, j.offline, j.cord], [false, false, false, false])
  assert.deepEqual([j.patch, j.row, j.gateUntil, j.lamp, j.alertId, j.rank], ["blocked", "blocked", null, "", null, 2])
  assert.deepEqual([j.firstUnix, j.lastUnix], [0, 4102444800])
  assert.equal(Object.keys(j).includes("evil"), false)
  const off = w.bay.jacks[1]
  assert.deepEqual([off.ip, off.tail, off.strip, off.gateUntil, off.rank], ["", ":0b", [], null, 3], "offline without a rank reads as offline; a MAC tail without an address")
  assert.deepEqual(w.bay.lamps.map((l) => l.kind), ["threat", "new_device", "arp_spoof", "rebind", "lookups"], "always the five, in order")
  assert.deepEqual(w.bay.lamps[3], { kind: "rebind", count: 3, tone: "high", alertId: 4 }, "the first one of a kind")
  assert.deepEqual(w.bay.lamps[0], { kind: "threat", count: 0, tone: "", alertId: null }, "bad numbers and tones read as nothing")
  assert.deepEqual(w.bay.lamps[1], { kind: "new_device", count: 0, tone: "", alertId: null }, "a missing lamp is dark")
  assert.deepEqual(w.bay.calls.map((c) => c.id), [3, 4, 1], "newest first; a repeated id and a bad key are dropped; ties keep their order")
  const c1 = w.bay.calls[2]
  assert.deepEqual([c1.lamp, c1.tone, c1.mac, c1.relatedMac, c1.severity], ["threat", "high", null, null, "high"], "lamp and tone are worked out when the backend's are not valid")
  assert.equal(c1.subject.length, 255)
  assert.equal(w.bay.calls[1].lamp, "lookups", "an unknown kind rings the lookups lamp")
  assert.equal(w.bay.calls[1].tone, "warn")
  assert.deepEqual([w.bay.flipCount, w.bay.quietSince], [0, 0])
})

test("the arrays are capped: 256 jacks, 50 calls and alerts, 128 devices", () => {
  const jacks = []
  const calls = []
  const alerts = []
  const devices = []
  for (let i = 0; i < 400; i++) {
    jacks.push({ mac: mac(i), ip: "192.0.2.1" })
    calls.push({ id: i, key: "a1b2c3d4" + i.toString(16).padStart(8, "0"), kind: "threat", lastUnix: i })
    alerts.push({ id: i, key: "a1b2c3d4" + i.toString(16).padStart(8, "0"), kind: "threat" })
    devices.push({ mac: mac(i) })
  }
  const w = Model.normalizeState({ watchdog: { alerts, devices, bay: { jacks, calls } } }).watchdog
  assert.equal(w.bay.jacks.length, 256)
  assert.equal(w.bay.calls.length, 50)
  assert.equal(w.alerts.length, 50)
  assert.equal(w.devices.length, 128)
  assert.equal(w.bay.jacks[255].mac, mac(255), "the first ones are kept, in order")
})

test("a bad strip, tail or unix time never reaches the panel", () => {
  const w = Model.normalizeState({ watchdog: { bay: { jacks: [
    { mac: mac(1), tail: "·999999", strip: [{}, "a\u0007b", "", "ok"] },
    { mac: mac(2), ip: "192.0.2.77", tail: ":zz", gateUntil: -9 },
    { mac: mac(3), gateUntil: 1794123572.9 }
  ] } } }).watchdog
  assert.deepEqual(w.bay.jacks.map((j) => j.tail), [":01", "·77", ":03"])
  assert.deepEqual(w.bay.jacks[0].strip, ["ab", "ok"])
  assert.equal(w.bay.jacks[1].gateUntil, null)
  assert.equal(w.bay.jacks[2].gateUntil, 1794123572, "whole seconds")
})

test("the view carries the watchdog", () => {
  assert.equal(view("watchdog-rest").watchdog.bay.jacks.length, 8)
  assert.equal(view("healthy").watchdog.status, "unknown")
})

// ---- the route -------------------------------------------------------------

test("watchdogPresent: answered ok, or answered once and failing since; never absent, unconfigured or unknown", () => {
  const p = (status, polledAt) => Model.watchdogPresent({ watchdog: Model.normalizeState({ watchdog: { status, polledAt } }).watchdog })
  assert.equal(p("ok", 0), true)
  assert.equal(p("ok", 5), true)
  assert.equal(p("auth", 5), true)
  assert.equal(p("tls", 5), true)
  assert.equal(p("unreachable", 5), true)
  assert.equal(p("auth", 0), false)
  assert.equal(p("unreachable", 0), false)
  assert.equal(p("absent", 5), false, "a real Pi-hole answers too, and there is nothing to open")
  assert.equal(p("unconfigured", 5), false)
  assert.equal(p("unknown", 5), false)
  assert.equal(Model.watchdogPresent({}), false)
  assert.equal(Model.watchdogPresent(null), false)
  assert.equal(Model.watchdogPresent(view("healthy")), false)
  for (const n of FIXTURES) assert.equal(Model.watchdogPresent(view("watchdog-" + n)), true, n)
})

test("with a watchdog the Pi-hole's place opens it, carrying the calls waiting; the resolver beyond opens DNS", () => {
  for (const n of FIXTURES) {
    const r = Model.routeModel(view("watchdog-" + n), NOW_S)
    assert.equal(r.kind, "route", n)
    assert.deepEqual(r.nodes.map((x) => x.id), ["pc", "ap", "ph", "up"], n)
    assert.equal(node(r, "ph").open, "watchdog", n)
    assert.equal(node(r, "up").open, "dns", n)
    assert.equal(node(r, "ap").open, "wifi", n)
  }
  const badge = (n) => node(Model.routeModel(view("watchdog-" + n), NOW_S), "ph").badge
  assert.deepEqual(badge("rest"), { n: 2, tone: "urgent" }, "a high call makes it urgent")
  assert.deepEqual(badge("n30"), { n: 2, tone: "urgent" })
  assert.deepEqual(badge("arp"), { n: 3, tone: "urgent" })
  assert.deepEqual(badge("mode"), { n: 2, tone: "urgent" })
  assert.equal(badge("calm"), null, "no calls waiting, no count")
})

test("calls that are all warnings are a warning badge", () => {
  const v = edited("rest", (r) => {
    r.watchdog.bay.calls = r.watchdog.bay.calls.filter((c) => c.kind === "new_device")
  })
  assert.deepEqual(node(Model.routeModel(v, NOW_S), "ph").badge, { n: 1, tone: "warning" })
})

test("the leak badge is on the resolver's node, and the Pi-hole's carries the calls", () => {
  const r = Model.routeModel(view("watchdog-rest"), NOW_S)
  assert.deepEqual(node(r, "up").badge, { n: 2, tone: "warning" }, "the fixture's machine has two profiles that bypass the Pi-hole")
  assert.deepEqual(node(r, "ph").badge, { n: 2, tone: "urgent" })
})

test("a failing watchdog that answered once keeps its door; one that never answered, or is absent, opens DNS", () => {
  const door = (edit) => {
    const v = edited("rest", edit)
    const r = Model.routeModel(v, NOW_S)
    return [node(r, "ph").open, node(r, "ph").badge, Model.routeTarget(v, "ph")]
  }
  assert.deepEqual(door((r) => { r.watchdog.status = "unreachable" }), ["watchdog", { n: 2, tone: "urgent" }, "watchdog"])
  assert.deepEqual(door((r) => { r.watchdog.status = "auth"; r.watchdog.polledAt = 0 }), ["dns", null, "dns"])
  assert.deepEqual(door((r) => { r.watchdog.status = "absent" }), ["dns", null, "dns"], "absent keeps polledAt on the Pi's side; still no tab")
  assert.deepEqual(door((r) => { r.watchdog.status = "unconfigured" }), ["dns", null, "dns"])
  assert.deepEqual(door((r) => { delete r.watchdog }), ["dns", null, "dns"])
})

test("routeStops and routeTarget follow the doors", () => {
  assert.deepEqual(Model.routeStops(view("watchdog-rest")), ["ap", "ph", "up"])
  assert.equal(Model.routeTarget(view("watchdog-rest"), "ph"), "watchdog")
  assert.equal(Model.routeTarget(view("watchdog-rest"), "up"), "dns")
  assert.equal(Model.routeTarget(view("watchdog-rest"), "ap"), "wifi")
  assert.equal(Model.routeTarget(view("watchdog-rest"), "pc"), "")
  assert.equal(Model.routeTarget(view("healthy"), "ph"), "dns")
})

test("the no-DNS node stays the way to the DNS view even with a watchdog: nothing is beyond it", () => {
  const v = Model.effective(Model.normalizeState(Object.assign({}, raw("none"), { watchdog: raw("watchdog-rest").watchdog })), Model.emptyPending(), NOW_MS, NOW_MS)
  const r = Model.routeModel(v, NOW_S)
  assert.equal(r.kind, "none")
  assert.equal(node(r, "ph").open, "dns")
  assert.equal(node(r, "ph").badge, null)
})

test("the Pi-hole in the way but idle, and the first-probe route, take the same doors", () => {
  const wdOf = raw("watchdog-rest").watchdog
  for (const n of ["custom", "unknown"]) {
    const v = Model.effective(Model.normalizeState(Object.assign({}, raw(n), { watchdog: wdOf })), Model.emptyPending(), NOW_MS, NOW_MS)
    const r = Model.routeModel(v, NOW_S)
    assert.equal(node(r, "ph").open, "watchdog", n)
    assert.deepEqual(node(r, "ph").badge, { n: 2, tone: "urgent" }, n)
    assert.equal(node(r, "up").open, "dns", n)
  }
})

test("main view's route row has the resolver as a stop, and the cursor still starts on the route", () => {
  const rows = Model.focusRows(view("watchdog-rest"), { view: "main" })
  assert.deepEqual(row(rows, "route").items, ["ap", "ph", "up"])
  assert.deepEqual(Model.initialCursor(rows, "main"), { row: "route", item: 0 })
})

// ---- navigation ------------------------------------------------------------

// ---- the held order --------------------------------------------------------

test("holdOrder: the jacks' order at first; then the held ones that still exist, new ones at the end", () => {
  const jacks = wd("rest").bay.jacks
  const first = Model.holdOrder([], jacks)
  assert.deepEqual(first, jacks.map((j) => j.mac))
  assert.deepEqual(Model.holdOrder(undefined, jacks), first)
  assert.deepEqual(Model.holdOrder(null, jacks), first)
  assert.deepEqual(Model.holdOrder([], []), [])
  // the alert on ·40 goes away and a label changes: the jacks arrive in another order, the board stays
  const shuffled = [jacks[2], jacks[7], jacks[0], jacks[5], jacks[1], jacks[3], jacks[4], jacks[6]]
  assert.deepEqual(Model.holdOrder(first, shuffled), first)
  // a device that left drops out, a new one goes last, whatever its rank
  const fresh = { mac: mac(99) }
  const next = Model.holdOrder(first, [fresh].concat(jacks.filter((j) => j.tail !== "·12")))
  assert.deepEqual(next, first.filter((m) => m !== mac(12)).concat([mac(99)]))
  // the held order wins over a bigger list
  assert.deepEqual(Model.holdOrder([mac(51), mac(40)], [{ mac: mac(40) }, { mac: mac(51) }, { mac: mac(2) }]), [mac(51), mac(40), mac(2)])
  // junk and repeats are ignored
  assert.deepEqual(Model.holdOrder([mac(1), mac(1), 5, null], [{ mac: mac(1) }, { mac: mac(1) }, null, {}, { mac: 3 }]), [mac(1)])
  assert.deepEqual(Model.holdOrder("x", [{ mac: mac(1) }]), [mac(1)])
  assert.deepEqual(Model.holdOrder([mac(1)], "x"), [])
  const prev = [mac(1), mac(2)]
  Model.holdOrder(prev, [{ mac: mac(3) }])
  assert.deepEqual(prev, [mac(1), mac(2)], "the held order is not changed in place")
})

test("holdOrder: a jack that arrives goes in front of the offline ones, which stay last", () => {
  const jacks = wd("n30").bay.jacks
  const first = Model.holdOrder([], jacks)
  const offline = jacks.filter((j) => j.offline).map((j) => j.mac)
  assert.equal(offline.length, 2)
  assert.deepEqual(first.slice(-2), offline, "the jacks come with the offline ones last")
  // one arrives (the list puts it where its rank says, here first): it sits after the 28 online jacks
  const a = { mac: mac(98), offline: false }
  const one = Model.holdOrder(first, [a].concat(jacks))
  assert.equal(one.length, 31)
  assert.deepEqual(one.slice(0, 28), first.slice(0, 28), "the held ones keep their places")
  assert.equal(one[28], mac(98))
  assert.deepEqual(one.slice(-2), offline)
  // several arrive: in the order the list brings them, still in front of the offline ones
  const b = { mac: mac(97), offline: false }
  const two = Model.holdOrder(first, jacks.concat([a, b]))
  assert.deepEqual(two.slice(28), [mac(98), mac(97)].concat(offline))
  // one that arrives offline goes last of all
  const c = { mac: mac(96), offline: true }
  assert.deepEqual(Model.holdOrder(first, jacks.concat([c])), first.concat([mac(96)]))
  // an offline jack that comes online keeps its place; a newcomer goes in front of the one still offline
  const back = jacks.map((j) => (j.mac === offline[0] ? Object.assign({}, j, { offline: false }) : j))
  const up = Model.holdOrder(first, back.concat([a]))
  assert.deepEqual(up, first.slice(0, 29).concat([mac(98)], first.slice(29)))
  // a jack that turns offline stays where it is; a newcomer is put after the last online jack
  const off = jacks.map((j) => (j.tail === "·70" ? Object.assign({}, j, { offline: true }) : j))
  const turned = Model.holdOrder(first, off.concat([a]))
  assert.equal(turned.indexOf(mac(98)), 28, "after the last held online jack (·101), in front of the offline run")
  assert.equal(turned.indexOf(jacks.find((j) => j.tail === "·70").mac), first.indexOf(jacks.find((j) => j.tail === "·70").mac))
  // nothing is offline: the new one goes last; only offline ones held: the new one goes first
  const rest = wd("rest").bay.jacks
  assert.deepEqual(Model.holdOrder(Model.holdOrder([], rest), rest.concat([a])), Model.holdOrder([], rest).concat([mac(98)]))
  const only = [{ mac: mac(1), offline: true }, { mac: mac(2), offline: true }]
  assert.deepEqual(Model.holdOrder([mac(1), mac(2)], only.concat([a])), [mac(98), mac(1), mac(2)])
  // the very first order is the jacks' own, whatever their flags
  assert.deepEqual(Model.holdOrder([], [{ mac: mac(1), offline: true }, a]), [mac(1), mac(98)])
})

// ---- the bays --------------------------------------------------------------

// ---- the gate clock --------------------------------------------------------

test("gateLeft counts down to gateUntil, and is 0 with no gate or past it", () => {
  const phone = jackOf("rest", "·23")
  assert.equal(Model.gateLeft(phone, NOW_S), 872)
  assert.equal(Model.gateLeft(phone, NOW_S + 100), 772)
  assert.equal(Model.gateLeft(phone, NOW_S + 871.2), 1, "a part of a second still counts")
  assert.equal(Model.gateLeft(phone, NOW_S + 872), 0)
  assert.equal(Model.gateLeft(phone, NOW_S + 5000), 0)
  assert.equal(Model.gateLeft(jackOf("rest", "·51"), NOW_S), 0, "no gate")
  assert.equal(Model.gateLeft({ gateUntil: null }, NOW_S), 0)
  assert.equal(Model.gateLeft({}, NOW_S), 0)
  assert.equal(Model.gateLeft(null, NOW_S), 0)
  assert.equal(Model.gateLeft({ gateUntil: "soon" }, NOW_S), 0)
})

test("formatGate: m:ss with unpadded minutes", () => {
  assert.equal(Model.formatGate(872), "14:32")
  assert.equal(Model.formatGate(300), "5:00")
  assert.equal(Model.formatGate(59), "0:59")
  assert.equal(Model.formatGate(60), "1:00")
  assert.equal(Model.formatGate(61), "1:01")
  assert.equal(Model.formatGate(1800), "30:00")
  assert.equal(Model.formatGate(3600), "60:00")
  assert.equal(Model.formatGate(0), "0:00")
  assert.equal(Model.formatGate(-5), "0:00")
  assert.equal(Model.formatGate(NaN), "0:00")
  assert.equal(Model.formatGate(871.9), "14:31")
  assert.equal(Model.formatGate(Model.gateLeft(jackOf("rest", "·23"), NOW_S)), "14:32", "the mockup's 14:32 at the fixture's clock")
})

test("needsClock: the watchdog view ticks while a gate is open, and stops when it has run out", () => {
  const rest = view("watchdog-rest")
  const p = Model.emptyPending()
  assert.equal(Model.needsClock(rest, p, NOW_S), false, "a quiet view needs no clock")
  assert.equal(Model.needsClock(rest, p, NOW_S, { view: "main" }), false, "a gate counts down only on its own view")
  assert.equal(Model.needsClock(rest, p, NOW_S, { view: "watchdog" }), true)
  assert.equal(Model.needsClock(rest, p, NOW_S + 871, { view: "watchdog" }), true)
  assert.equal(Model.needsClock(rest, p, NOW_S + 872, { view: "watchdog" }), false)
  assert.equal(Model.needsClock(view("watchdog-calm"), p, NOW_S, { view: "watchdog" }), false, "no gate open")
  assert.equal(Model.needsClock(rest, p, NOW_S, {}), false)
  assert.equal(Model.needsClock(rest, p, NOW_S, null), false)
  // the old reasons still hold, with or without the context
  const paused = view("paused")
  assert.equal(Model.needsClock(paused, p, NOW_S), true)
  assert.equal(Model.needsClock(paused, p, NOW_S, { view: "watchdog" }), true)
  assert.equal(Model.needsClock(view("healthy"), Model.withPending(p, { pause: "pause" }, NOW_MS), NOW_S, { view: "watchdog" }), true)
  assert.equal(Model.needsClock(view("healthy"), p, NOW_S, { view: "watchdog" }), false, "no watchdog at all")
})

// ---- argv ------------------------------------------------------------------

const M1 = "02:00:00:00:00:17"

test("argvWatchdog: each verb builds its argv through the absolute binary", () => {
  const a = (verb, args) => Model.argvWatchdog(BIN, verb, args)
  assert.deepEqual(a("patch", [M1, "pass"]), [BIN, "watchdog", "patch", M1, "pass"])
  assert.deepEqual(a("patch", [M1, "blocked"]), [BIN, "watchdog", "patch", M1, "blocked"])
  for (const s of [0, 300, 1800, 3600]) assert.deepEqual(a("gate", [M1, s]), [BIN, "watchdog", "gate", M1, String(s)])
  assert.deepEqual(a("gate", [M1, "1800"]), [BIN, "watchdog", "gate", M1, "1800"], "a number as text")
  assert.deepEqual(a("label", [M1, "Living room TV"]), [BIN, "watchdog", "label", M1, "Living room TV"])
  assert.deepEqual(a("label", [M1]), [BIN, "watchdog", "label", M1], "no text: clear")
  assert.deepEqual(a("know", [M1]), [BIN, "watchdog", "know", M1])
  assert.deepEqual(a("forget", [M1]), [BIN, "watchdog", "forget", M1])
  assert.deepEqual(a("ack", [7]), [BIN, "watchdog", "ack", "7"])
  assert.deepEqual(a("ack", ["12"]), [BIN, "watchdog", "ack", "12"])
  assert.deepEqual(a("ack", [0]), [BIN, "watchdog", "ack", "0"])
  assert.deepEqual(a("ack-all", []), [BIN, "watchdog", "ack-all"])
  assert.deepEqual(a("ack-all"), [BIN, "watchdog", "ack-all"])
  assert.deepEqual(a("exempt-default", ["on"]), [BIN, "watchdog", "exempt-default", "on"])
  assert.deepEqual(a("exempt-default", ["off"]), [BIN, "watchdog", "exempt-default", "off"])
  assert.deepEqual(a("pin", ["set"]), [BIN, "watchdog", "pin", "set"])
  assert.deepEqual(a("pin", ["clear"]), [BIN, "watchdog", "pin", "clear"])
})

test("argvWatchdog: a label is cleaned of control characters, trimmed and cut at 24; nothing left clears it", () => {
  const lab = (t) => Model.argvWatchdog(BIN, "label", [M1, t])
  assert.deepEqual(lab("  Hall\u0007way\tcam \n"), [BIN, "watchdog", "label", M1, "Hallwaycam"])
  assert.deepEqual(lab("x".repeat(60)), [BIN, "watchdog", "label", M1, "x".repeat(24)])
  assert.deepEqual(lab("a".repeat(23) + " bbbb"), [BIN, "watchdog", "label", M1, "a".repeat(23)], "the cut leaves no trailing space")
  assert.deepEqual(lab("\u202eevil\u202c"), [BIN, "watchdog", "label", M1, "evil"], "bidi overrides go")
  assert.deepEqual(lab(""), [BIN, "watchdog", "label", M1])
  assert.deepEqual(lab("   "), [BIN, "watchdog", "label", M1])
  assert.deepEqual(lab("\u0000\u0007"), [BIN, "watchdog", "label", M1])
  assert.deepEqual(lab("--force"), [BIN, "watchdog", "label", M1, "--force"], "a label is one argument; the backend reads it as text")
  assert.equal(Model.argvWatchdog(BIN, "label", [M1, 5]), null)
  assert.equal(Model.argvWatchdog(BIN, "label", [M1, "a", "b"]), null, "one text argument")
  assert.equal(Model.argvWatchdog(BIN, "label", []), null)
})

test("argvWatchdog rejects a bad binary, verb, MAC, number or extra argument", () => {
  const a = (verb, args, bin) => Model.argvWatchdog(bin === undefined ? BIN : bin, verb, args)
  for (const bin of ["", "squelch", "./squelch", null, undefined, 5]) assert.equal(Model.argvWatchdog(bin, "ack-all", []), null, String(bin))
  for (const verb of ["", "rm", "alerts", "devices", "exempt", "unexempt", "block", "unblock", "block-this", "know-all", "ack ", "PATCH", "constructor", "__proto__", "pin set", "pin-set", null, undefined, 7]) {
    assert.equal(a(verb, [M1]), null, String(verb))
  }
  // MACs: lower-case colon form only
  for (const bad of ["02:00:00:00:00:ZZ", "02:00:00:00:00:17;reboot", "02-00-00-00-00-17", "02:00:00:00:00:1", "02:00:00:00:00:17:aa", "", "--force", "02:00:00:00:00:17 ", "02:00:00:00:00:AB", null, 5, undefined]) {
    assert.equal(a("patch", [bad, "pass"]), null, "patch " + bad)
    assert.equal(a("gate", [bad, 300]), null, "gate " + bad)
    assert.equal(a("label", [bad, "x"]), null, "label " + bad)
    assert.equal(a("know", [bad]), null, "know " + bad)
    assert.equal(a("forget", [bad]), null, "forget " + bad)
  }
  // patch
  for (const bad of ["", "exempt", "PASS", "ads-pass", "pass ", null, 1, undefined]) assert.equal(a("patch", [M1, bad]), null, "patch " + bad)
  assert.equal(a("patch", [M1]), null)
  assert.equal(a("patch", [M1, "pass", "x"]), null)
  assert.equal(a("patch", []), null)
  assert.equal(a("patch"), null)
  // gate: only the lengths the panel offers, and 0
  for (const bad of [1, 299, 301, 3601, 7200, -1, 1.5, NaN, Infinity, "5", "03600", "300 ", "0x12c", "", "abc", null, undefined, true, [], {}]) assert.equal(a("gate", [M1, bad]), null, "gate " + String(bad))
  assert.equal(a("gate", [M1]), null)
  assert.equal(a("gate", [M1, 300, 1]), null)
  // ack: a whole number
  for (const bad of [-1, 1.5, NaN, Infinity, "-1", "1.5", "7x", "", " 7", "1e3", null, undefined, true, [], 2 ** 60, "9".repeat(20)]) assert.equal(a("ack", [bad]), null, "ack " + String(bad))
  assert.equal(a("ack", []), null)
  assert.equal(a("ack", [1, 2]), null)
  // no arguments where there should be none
  assert.equal(a("ack-all", ["x"]), null)
  assert.equal(a("ack-all", [1]), null)
  assert.equal(a("know", []), null)
  assert.equal(a("know", [M1, "label"]), null)
  assert.equal(a("forget", [M1, "x"]), null)
  // exempt-default
  for (const bad of ["", "ON", "true", "1", "yes", true, false, null, undefined]) assert.equal(a("exempt-default", [bad]), null, "exempt-default " + String(bad))
  assert.equal(a("exempt-default", []), null)
  assert.equal(a("exempt-default", ["on", "off"]), null)
  // args must be a list
  assert.equal(a("know", M1), null)
  assert.equal(a("know", { 0: M1 }), null)
})

test("argvWatchdog never takes a PIN: pin has set and clear and nothing else", () => {
  const a = (args) => Model.argvWatchdog(BIN, "pin", args)
  for (const bad of [["1234"], ["set", "1234"], ["1234", "set"], ["clear", "1234"], [1234], ["set1234"], ["SET"], ["Set"], [""], [], ["change"], ["set", "clear"], undefined, null, "set", "1234", 1234]) {
    assert.equal(a(bad), null, JSON.stringify(bad))
  }
  assert.equal(Model.argvWatchdog(BIN, "pin"), null)
  assert.equal(Model.argvWatchdog(BIN, "pin 1234", []), null)
  // and no verb takes a four-digit argument by accident
  for (const out of [Model.argvWatchdog(BIN, "pin", ["set"]), Model.argvWatchdog(BIN, "pin", ["clear"])]) {
    assert.equal(out.some((x) => /\d{4}/.test(x)), false)
  }
})

// ---- the keyboard rows -----------------------------------------------------

test("device ticket: a jack that passes has no gate row; ALWAYS and FIXED have no cord and no gate", () => {
  const pass = rowsOf(view("watchdog-rest"), { ticket: { kind: "device", mac: jackOf("rest", "·40").mac, alertId: null } })
  assert.deepEqual(ids(pass), ["label", "patch", "tactions"], "already ADS PASS: no gate; a detail has its own stops alone")
  assert.deepEqual(row(pass, "tactions").items, ["forget"], "no Close: Esc and ‹ do that")
  const router = rowsOf(view("watchdog-rest"), { ticket: { kind: "device", mac: jackOf("rest", "·1").mac, alertId: null } })
  assert.deepEqual(ids(router), ["label"], "the router is never forgotten, so it has no buttons")
  const printer = rowsOf(view("watchdog-n30"), { ticket: { kind: "device", mac: jackOf("n30", "·31").mac, alertId: null } })
  assert.deepEqual(ids(printer), ["label", "tactions"], "fixed: only the label")
  assert.deepEqual(row(printer, "tactions").items, ["forget"])
})

test("device ticket in the exempt-by-default mode: a cord and a passing jack read from the same patch", () => {
  const pc = rowsOf(view("watchdog-mode"), { ticket: { kind: "device", mac: jackOf("mode", "·10").mac, alertId: null } })
  assert.deepEqual(ids(pc), ["label", "patch", "gate", "tactions"], "a cord to blocked is blocked: it can have a gate")
  const free = rowsOf(view("watchdog-mode"), { ticket: { kind: "device", mac: jackOf("mode", "·51").mac, alertId: null } })
  assert.deepEqual(ids(free), ["label", "patch", "tactions"], "·51 passes by the normal wiring: no gate")
})

test("device ticket: an offline jack has no gate (the Pi has none for it); an unknown or gone jack has Close alone", () => {
  const old = rowsOf(view("watchdog-n30"), { ticket: { kind: "device", mac: jackOf("n30", ":0f").mac, alertId: null } })
  assert.deepEqual(ids(old), ["label", "patch", "tactions"])
  assert.deepEqual(row(old, "tactions").items, ["forget"])
  const gone = rowsOf(view("watchdog-rest"), { ticket: { kind: "device", mac: mac(777), alertId: null } })
  assert.deepEqual(ids(gone), [], "a gone device has nothing to press: the panel closes its page")
})

test("alert ticket: dismiss, Mark known for a new device, Open for a jack (no Close: Esc and the call's row do that)", () => {
  const v = view("watchdog-rest")
  const newDev = rowsOf(v, { ticket: { kind: "alert", mac: null, alertId: 2 } })
  assert.deepEqual(ids(newDev), ["tactions"], "a detail has its own stops alone")
  assert.deepEqual(row(newDev, "tactions").items, ["dismiss", "know", "open"])
  const threat = rowsOf(v, { ticket: { kind: "alert", mac: null, alertId: 1 } })
  assert.deepEqual(row(threat, "tactions").items, ["dismiss", "open"])
  const arp = rowsOf(view("watchdog-arp"), { ticket: { kind: "alert", mac: null, alertId: 3 } })
  assert.deepEqual(row(arp, "tactions").items, ["dismiss", "open"], "open the second card's jack")
  assert.equal(ids(arp).includes("label"), false)
  // a device already known is not offered again
  const known = edited("rest", (r) => { for (const j of r.watchdog.bay.jacks) if (j.mac === mac(216)) j.known = true })
  assert.deepEqual(row(rowsOf(known, { ticket: { kind: "alert", mac: null, alertId: 2 } }), "tactions").items, ["dismiss", "open"])
  // an alert that rings no jack and names none: dismiss alone
  const lan = edited("rest", (r) => { r.watchdog.bay.calls[0].mac = null })
  assert.deepEqual(row(rowsOf(lan, { ticket: { kind: "alert", mac: null, alertId: 1 } }), "tactions").items, ["dismiss"])
  const lanNew = edited("rest", (r) => { r.watchdog.bay.calls[1].mac = null })
  assert.deepEqual(row(rowsOf(lanNew, { ticket: { kind: "alert", mac: null, alertId: 2 } }), "tactions").items, ["dismiss"])
  // an alert that is gone has no buttons (its ticket closes with the next state)
  assert.equal(row(rowsOf(v, { ticket: { kind: "alert", mac: null, alertId: 99 } }), "tactions"), undefined)
  assert.equal(row(rowsOf(v, { ticket: { kind: "alert", mac: null, alertId: null } }), "tactions"), undefined)
})

// ---- the board's words (components/PatchBay.qml, WatchdogView.qml) -----------

test("jackWord: BLOCKED, PASS, ALWAYS, FIXED, and a gate's time left only on a blocked jack", () => {
  const word = (n, tail, nowS) => Model.jackWord(jackOf(n, tail), nowS === undefined ? NOW_S : nowS)
  assert.deepEqual(word("rest", "·23"), { kind: "gate", left: 872, text: "14:32" })
  assert.deepEqual(word("rest", "·23", NOW_S + 100), { kind: "gate", left: 772, text: "12:52" })
  assert.deepEqual(word("rest", "·23", NOW_S + 872), { kind: "blocked", left: 0, text: "" }, "a gate that has run out is shut")
  assert.equal(word("rest", "·40").kind, "pass")
  assert.equal(word("rest", "·51").kind, "blocked")
  assert.equal(word("rest", "·1").kind, "always")
  assert.equal(word("n30", "·31").kind, "fixed")
  // a gate that rides on a jack that passes is not drawn: ADS PASS needs no gate
  assert.equal(Model.jackWord({ patch: "pass", gateUntil: NOW_S + 60 }, NOW_S).kind, "pass")
  assert.equal(Model.jackWord(null, NOW_S).kind, "blocked")
})

test("jackReadout: the name and the state of a jack, as the mockup's line under the board says them", () => {
  const read = (n, tail, nowS) => Model.jackReadout(jackOf(n, tail), nowS === undefined ? NOW_S : nowS)
  const how = (r) => [r.how.key, r.how.args]
  assert.deepEqual(read("rest", "·23").name, "Sam's phone")
  assert.deepEqual(how(read("rest", "·23")), ["wd.how.gate", ["14:32"]], "gate open, 14:32 left")
  assert.deepEqual(how(read("rest", "·1")), ["wd.how.always", []], "router: ALWAYS, never ADS PASS")
  assert.deepEqual(how(read("rest", "·40")), ["wd.how.passCord", []], "the TV is a cord to ADS PASS")
  assert.deepEqual(how(read("rest", "·51")), ["wd.how.blockedNormal", []])
  assert.deepEqual(how(read("mode", "·10")), ["wd.how.blockedCord", []], "in the other mode a cord is to BLOCKED")
  assert.deepEqual(how(read("mode", "·51")), ["wd.how.passNormal", []])
  assert.equal(read("n30", "·31").how.key, "wd.how.fixedPass")
  const fixedBlocked = Model.jackReadout(Object.assign({}, jackOf("n30", "·31"), { row: "blocked" }), NOW_S)
  assert.equal(fixedBlocked.how.key, "wd.how.fixedBlocked")
  const fresh = read("rest", "·216")
  assert.deepEqual([fresh.name, fresh.tail, fresh.isNew, fresh.offline], ["", "·216", true, false], "no name: the caller shows the address")
  const off = read("n30", ":0f")
  assert.deepEqual([off.tail, off.offline], [":0f", true])
  assert.equal(read("rest", "·51").isNew, false)
})

test("boardHead: qbp's address, the devices on the board and how many are offline", () => {
  assert.deepEqual(Model.boardHead(view("watchdog-rest")), { qbp: "·2", devices: 8, offline: 0 })
  assert.deepEqual(Model.boardHead(view("watchdog-n30")), { qbp: "·2", devices: 30, offline: 2 })
  assert.deepEqual(Model.boardHead(view("healthy")), { qbp: "·153", devices: 0, offline: 0 }, "a Pi-hole without a watchdog has no devices")
  assert.equal(Model.boardHead(view("unconfigured")).qbp, "", "no Pi-hole, no address")
})

test("jackOf and callOf find a jack by its mac and a call by its id", () => {
  const v = view("watchdog-rest")
  assert.equal(Model.jackOf(v, jackOf("rest", "·23").mac).tail, "·23")
  assert.equal(Model.jackOf(v, "02:00:00:00:ff:ff"), null)
  assert.equal(Model.callOf(v, 1).kind, "threat")
  assert.equal(Model.callOf(v, 99), null)
})

// ---- the queue and the tickets: Model's words ---------------------------------

const FMT = { clock: (s) => "C" + (s - NOW_S), date: (s) => "D" + (s - NOW_S), stamp: (s) => "S" + (s - NOW_S) }
const say = (w) => (w === null ? null : w.key === "" ? w.text : w.key + (w.args.length ? "(" + w.args.join("|") + ")" : ""))
const callIn = (v, id) => Model.callOf(v, id)

test("a call's title is the Pi's word for its kind, in capitals; an unknown kind is spelt out", () => {
  const titles = { threat: "wd.call.threat", new_device: "wd.call.newDevice", arp_spoof: "wd.call.arpSpoof", rebind: "wd.call.rebind", dga: "wd.call.dga", tunnel: "wd.call.tunnel", beacon: "wd.call.beacon", burst: "wd.call.burst" }
  for (const [kind, key] of Object.entries(titles)) assert.equal(Model.callTitle({ kind }).key, key, kind)
  assert.deepEqual(say(Model.callTitle({ kind: "odd_thing" })), "ODD THING")
  const cat = JSON.parse(fs.readFileSync(path.join(__dirname, "..", "i18n", "en.json"), "utf8"))
  assert.equal(cat["wd.call.threat"], "THREAT BLOCKED")
  assert.equal(cat["wd.call.newDevice"], "NEW DEVICE")
  assert.equal(cat["wd.call.arpSpoof"], "ARP SPOOF")
  assert.equal(cat["wd.call.rebind"], "REBIND")
})

test("a call's brief: the subject and ×n, nothing for a new device, the address for the ARP spoof", () => {
  const v = view("watchdog-arp")
  assert.equal(say(Model.callBrief(v, callIn(v, 1))), "malware.example.org ×3")
  assert.equal(Model.callBrief(v, callIn(v, 2)), null, "a new device: its jack says it")
  assert.equal(say(Model.callBrief(v, callIn(v, 3))), "wd.brief.arp(192.0.2.1)")
  const once = edited("rest", (r) => { r.watchdog.bay.calls[0].count = 1 })
  assert.equal(say(Model.callBrief(once, callIn(once, 1))), "malware.example.org")
  const none = edited("rest", (r) => { r.watchdog.bay.calls[0].count = 1; r.watchdog.bay.calls[0].subject = "  " })
  assert.equal(Model.callBrief(none, callIn(none, 1)), null)
  const noAlert = edited("arp", (r) => { r.watchdog.alerts = [] })
  assert.equal(say(Model.callBrief(noAlert, callIn(noAlert, 3))), "wd.brief.arpPlain", "no address to name")
  assert.equal(Model.callBrief(v, null), null)
})

test("the jack's name in the queue: its name, else its tail, else LAN", () => {
  const v = view("watchdog-arp")
  assert.equal(say(Model.callJackName(v, callIn(v, 1))), "Living room TV")
  assert.equal(say(Model.callJackName(v, callIn(v, 2))), "·216")
  assert.equal(say(Model.callJackName(v, callIn(v, 3))), "wd.queue.lan")
  assert.equal(say(Model.callJackName(v, null)), "wd.queue.lan")
})

test("who an alert is about: asked by, joined as, the client that is no jack, or no line to ring", () => {
  const v = view("watchdog-arp")
  assert.equal(say(Model.callWho(v, callIn(v, 1))), "wd.who.asked(Living room TV|192.0.2.40)")
  assert.equal(say(Model.callWho(v, callIn(v, 2))), "wd.who.joined(·216|192.0.2.216)")
  assert.equal(say(Model.callWho(v, callIn(v, 3))), "wd.who.none")
  const noIp = edited("rest", (r) => { for (const j of r.watchdog.bay.jacks) if (j.tail === "·40" || j.mac === mac(216)) j.ip = "" })
  assert.equal(say(Model.callWho(noIp, callIn(noIp, 1))), "wd.who.askedNoIp(Living room TV)")
  assert.equal(say(Model.callWho(noIp, callIn(noIp, 2))), "wd.who.joinedNoIp(·216)")
  // a client that is no device on the board says who it is
  const stranger = edited("rest", (r) => { r.watchdog.bay.calls[0].mac = null; for (const al of r.watchdog.alerts) if (al.kind === "threat") al.client = "192.0.2.77" })
  const a = stranger.watchdog.alerts.find((x) => x.kind === "threat")
  assert.equal(say(Model.callWho(stranger, callIn(stranger, a.id))), "wd.who.client(192.0.2.77)")
  assert.equal(say(Model.callWho(v, null)), "wd.who.none")
})

test("the head of an alert ticket: severity, ×n and the times", () => {
  const v = view("watchdog-arp")
  assert.deepEqual(Model.callMeta(callIn(v, 1), FMT).map(say), ["wd.sev.high", "×3", "C-720 – C-480"])
  assert.deepEqual(Model.callMeta(callIn(v, 2), FMT).map(say), ["wd.sev.warn", "×1", "C-1740"], "one time when first and last read the same")
  assert.deepEqual(Model.callMeta(callIn(v, 3), FMT).map(say), ["wd.sev.high", "×12", "C-180 – C-60"])
})

test("the sentences of an alert ticket: one a kind, the ARP spoof names the two cards and the second one's jack", () => {
  const v = view("watchdog-arp")
  assert.deepEqual(Model.callWhy(v, callIn(v, 1), FMT).map(say), ["wd.why.threatMany(3)"])
  assert.deepEqual(Model.callWhy(v, callIn(v, 2), FMT).map(say), ["wd.why.newDevice"])
  assert.deepEqual(Model.callWhy(v, callIn(v, 3), FMT).map(say), [
    "wd.why.arpTwo(…:01|…:d8)", "wd.why.arpJackAt(·216|C-1740)", "wd.why.arpRisk"
  ])
  const once = edited("rest", (r) => { r.watchdog.bay.calls[0].count = 1 })
  assert.deepEqual(Model.callWhy(once, callIn(once, 1), FMT).map(say), ["wd.why.threat"])
  for (const [kind, key] of [["rebind", "rebind"], ["dga", "dga"], ["tunnel", "tunnel"], ["beacon", "beacon"], ["burst", "burst"], ["odd_thing", "other"]]) {
    const k = edited("rest", (r) => { r.watchdog.bay.calls[0].kind = kind })
    assert.deepEqual(Model.callWhy(k, callIn(k, 1), FMT).map(say), ["wd.why." + key], kind)
  }
  // a second card that is no jack, a router that is none, a jack that joined days ago, or with no time
  const noJack = edited("arp", (r) => { r.watchdog.bay.calls[0].relatedMac = null; r.watchdog.bay.jacks = r.watchdog.bay.jacks.filter((j) => j.mac !== mac(216)) })
  assert.deepEqual(Model.callWhy(noJack, callIn(noJack, 3), FMT).map(say), ["wd.why.arpTwo(…:01|…:d8)", "wd.why.arpRisk"], "the subject is still the second card")
  const noRouter = edited("arp", (r) => { r.watchdog.alerts[0].client = "192.0.2.99" })
  assert.equal(say(Model.callWhy(noRouter, callIn(noRouter, 3), FMT)[0]), "wd.why.arpSecond(…:d8)")
  const plain = edited("arp", (r) => { r.watchdog.bay.calls[0].subject = "not a mac"; r.watchdog.bay.calls[0].relatedMac = null })
  assert.equal(say(Model.callWhy(plain, callIn(plain, 3), FMT)[0]), "wd.why.arpPlain")
  const old = edited("arp", (r) => { for (const j of r.watchdog.bay.jacks) if (j.mac === mac(216)) j.firstUnix = NOW_S - 5 * 86400 })
  assert.equal(say(Model.callWhy(old, callIn(old, 3), FMT)[1]), "wd.why.arpJackOn(·216|D-432000)")
  const undated = edited("arp", (r) => { for (const j of r.watchdog.bay.jacks) if (j.mac === mac(216)) j.firstUnix = 0 })
  assert.equal(say(Model.callWhy(undated, callIn(undated, 3), FMT)[1]), "wd.why.arpJack(·216)")
  assert.deepEqual(Model.callWhy(v, null, FMT), [])
})

test("the subject of an alert ticket: its own; the ARP spoof says which address is answered twice", () => {
  const v = view("watchdog-arp")
  assert.equal(say(Model.callSubject(v, callIn(v, 1))), "malware.example.org")
  assert.equal(say(Model.callSubject(v, callIn(v, 3))), "wd.subject.arp(192.0.2.1)")
  const noAlert = edited("arp", (r) => { r.watchdog.alerts = [] })
  assert.equal(say(Model.callSubject(noAlert, callIn(noAlert, 3))), "wd.subject.arpPlain")
})

test("an alert ticket's buttons: Dismiss, Mark known for an unknown new device, Open for the jack or the second card's", () => {
  const v = view("watchdog-arp")
  assert.deepEqual(Model.alertActions(v, callIn(v, 1)), ["dismiss", "open"])
  assert.deepEqual(Model.alertActions(v, callIn(v, 2)), ["dismiss", "know", "open"])
  assert.deepEqual(Model.alertActions(v, callIn(v, 3)), ["dismiss", "open"])
  assert.deepEqual(Model.alertActions(v, null), [])
  assert.equal(say(Model.alertOpenTarget(v, callIn(v, 1)).label), "wd.act.openDevice")
  assert.equal(Model.alertOpenTarget(v, callIn(v, 1)).mac, mac(40))
  const arp = Model.alertOpenTarget(v, callIn(v, 3))
  assert.equal(say(arp.label), "wd.act.openTail(·216)")
  assert.equal(arp.mac, mac(216), "the second card's jack")
  assert.equal(Model.alertOpenTarget(v, null), null)
  const lan = edited("rest", (r) => { r.watchdog.bay.calls[0].mac = null })
  assert.equal(Model.alertOpenTarget(lan, callIn(lan, 1)), null)
})

test("a device ticket's buttons: Mark known or Forget (never the router's), then Close", () => {
  const v = view("watchdog-rest")
  assert.deepEqual(Model.deviceActions(jackOf("rest", "·216")), ["know", "close"])
  assert.deepEqual(Model.deviceActions(jackOf("rest", "·23")), ["forget", "close"])
  assert.deepEqual(Model.deviceActions(jackOf("rest", "·1")), ["close"])
  assert.deepEqual(Model.deviceActions(null), ["close"])
  assert.ok(v)
})

test("Mark known settles the calls that said the device was new", () => {
  const v = view("watchdog-rest")
  assert.deepEqual(Model.newDeviceCalls(v, mac(216)), [2])
  assert.deepEqual(Model.newDeviceCalls(v, mac(40)), [], "a threat is not settled by it")
  assert.deepEqual(Model.newDeviceCalls(v, mac(777)), [])
})

test("the queue's last line when nothing waits: how long it has been quiet", () => {
  assert.equal(say(Model.quietLine(view("watchdog-calm"), FMT)), "wd.queue.none", "no alert ever held")
  const quiet = edited("calm", (r) => { r.watchdog.bay.quietSince = NOW_S - 3600 })
  assert.equal(say(Model.quietLine(quiet, FMT)), "wd.queue.quiet(S-3600)")
})

test("the state word on a device ticket is the board's, with a gate's time", () => {
  const w = (tail, name) => Model.ticketWord(jackOf(name || "rest", tail), NOW_S)
  assert.deepEqual([w("·23").kind, say(w("·23").word)], ["gate", "14:32"])
  assert.deepEqual([w("·10").kind, say(w("·10").word)], ["blocked", "wd.rail.blocked"])
  assert.deepEqual([w("·40").kind, say(w("·40").word)], ["pass", "wd.rail.pass"], "ADS PASS in full on the ticket")
  assert.deepEqual([w("·1").kind, say(w("·1").word)], ["always", "wd.word.always"])
  assert.deepEqual([w("·31", "n30").kind, say(w("·31", "n30").word)], ["fixed", "wd.word.fixed"])
  assert.equal(say(Model.ticketWord(jackOf("rest", "·23"), NOW_S + 900).word), "wd.rail.blocked", "a gate that has run out reads as shut")
})

test("the meta line: address, MAC, host and when it was first seen; offline says so, no address leaves it out", () => {
  assert.deepEqual(Model.deviceMeta(jackOf("rest", "·23"), FMT).map(say), ["192.0.2.23", "02:00:00:00:00:17", "phone-7a", "wd.meta.seen(D-" + (NOW_S - 1793642644) + ")"])
  const off = jackOf("n30", ":0f")
  assert.deepEqual(Model.deviceMeta(off, FMT).map(say).slice(-2), [off.mac, "wd.meta.offline"], "offline: no address, no first seen")
  assert.equal(Model.deviceMeta(off, FMT).map(say).includes(""), false)
  assert.deepEqual(Model.deviceMeta(jackOf("rest", "·216"), FMT).map(say), ["192.0.2.216", mac(216), "wd.meta.seen(D-" + (NOW_S - 1794120960) + ")"], "no host name: none shown")
})

test("the patch row's caption and the ALWAYS and FIXED lines", () => {
  assert.deepEqual(Model.patchCaption(jackOf("rest", "·10")).map(say), ["wd.cap.blocked", "wd.cap.normal"])
  assert.deepEqual(Model.patchCaption(jackOf("rest", "·40")).map(say), ["wd.cap.pass", "wd.cap.cord"])
  assert.deepEqual(Model.patchCaption(jackOf("mode", "·10")).map(say), ["wd.cap.blocked", "wd.cap.cord"], "a cord to blocked in the other mode")
  assert.deepEqual(Model.patchCaption(jackOf("mode", "·51")).map(say), ["wd.cap.pass", "wd.cap.normal"])
  assert.equal(say(Model.jackNote(jackOf("rest", "·1"))), "wd.note.always")
  assert.equal(say(Model.jackNote(jackOf("n30", "·31"))), "wd.note.fixedPass")
  assert.equal(say(Model.jackNote(edited("n30", (r) => { for (const j of r.watchdog.bay.jacks) if (j.tail === "·31") j.row = "blocked" }).watchdog.bay.jacks.find((j) => j.tail === "·31"))), "wd.note.fixedBlocked")
  assert.equal(Model.jackNote(jackOf("rest", "·10")), null)
})

test("the gate row: open with the time left, shut with the lengths, nothing needed when it passes, none when it cannot be", () => {
  const g = (tail, name, now) => Model.gateRow(jackOf(name || "rest", tail), now === undefined ? NOW_S : now)
  assert.deepEqual(g("·23"), { show: true, state: "open", left: 872, text: "14:32" })
  assert.equal(g("·23", "rest", NOW_S + 900).state, "shut")
  assert.deepEqual(g("·10"), { show: true, state: "shut", left: 0, text: "" })
  assert.equal(g("·40").state, "notNeeded", "already ADS PASS")
  assert.equal(g("·1").show, false, "ALWAYS")
  assert.equal(g("·31", "n30").show, false, "FIXED")
  assert.equal(g(":0f", "n30").show, false, "an offline blocked jack: the Pi has no gate for it")
  assert.equal(g("·10", "mode").state, "shut", "a cord to blocked can have a gate")
  // the gate row's buttons are the keyboard's gate row
  const rows = rowsOf(view("watchdog-rest"), { ticket: { kind: "device", mac: jackOf("rest", "·23").mac, alertId: null } })
  assert.deepEqual(row(rows, "gate").items, ["shut"])
})

test("the label field: sent only when it changed, cleaned and cut at 24; empty clears", () => {
  assert.deepEqual(Model.labelEdit("Sam's phone", "Sam's phone"), { changed: false, text: "Sam's phone" })
  assert.deepEqual(Model.labelEdit("Sam's phone", "  Sam's phone  "), { changed: false, text: "Sam's phone" })
  assert.deepEqual(Model.labelEdit("Sam's phone", "Sam's tablet"), { changed: true, text: "Sam's tablet" })
  assert.deepEqual(Model.labelEdit("Sam's phone", ""), { changed: true, text: "" })
  assert.deepEqual(Model.labelEdit("", "   "), { changed: false, text: "" })
  assert.deepEqual(Model.labelEdit("", "x".repeat(40)), { changed: true, text: "x".repeat(24) })
  assert.deepEqual(Model.labelEdit(undefined, "a"), { changed: true, text: "a" })
  assert.equal(Model.LABEL_MAX, 24)
  assert.deepEqual(Model.argvWatchdog(BIN, "label", [mac(23), "x".repeat(40)]).slice(3), [mac(23), "x".repeat(24)])
})

test("a PIN is exactly four digits", () => {
  for (const ok of ["0000", "1234", "9999"]) assert.equal(Model.validPin(ok), true, ok)
  for (const bad of ["", "123", "12345", "12a4", " 123", "123 ", "١٢٣٤", "12\n4", null, undefined, 1234]) assert.equal(Model.validPin(bad), false, String(bad))
})

test("BLOCKED and ADS PASS run only when they change something, or shut an open gate", () => {
  const n = NOW_S
  assert.equal(Model.patchWanted(jackOf("rest", "·10"), "blocked", n), false, "already blocked, no gate")
  assert.equal(Model.patchWanted(jackOf("rest", "·10"), "pass", n), true)
  assert.equal(Model.patchWanted(jackOf("rest", "·23"), "blocked", n), true, "a patch shuts the gate, so the cord decides")
  assert.equal(Model.patchWanted(jackOf("rest", "·23"), "blocked", n + 900), false, "the gate has run out")
  assert.equal(Model.patchWanted(jackOf("rest", "·40"), "pass", n), false)
  assert.equal(Model.patchWanted(jackOf("rest", "·1"), "pass", n), false, "ALWAYS: nothing here patches it")
  assert.equal(Model.patchWanted(jackOf("n30", "·31"), "blocked", n), false, "FIXED")
  assert.equal(Model.patchWanted(jackOf("rest", "·10"), "other", n), false)
  assert.equal(Model.patchWanted(null, "pass", n), false)
})

test("literal words carry their text; the model says no word it has not got in the catalog", () => {
  assert.deepEqual(Model.lit("x"), { key: "", args: [], tone: "", text: "x" })
  assert.equal(Model.lit(null).text, "")
  const cat = JSON.parse(fs.readFileSync(path.join(__dirname, "..", "i18n", "en.json"), "utf8"))
  for (const n of FIXTURES) {
    const v = view("watchdog-" + n)
    for (const c of v.watchdog.bay.calls) {
      const words = [Model.callTitle(c), Model.callBrief(v, c), Model.callJackName(v, c), Model.callWho(v, c), Model.callSubject(v, c)]
        .concat(Model.callWhy(v, c, FMT), Model.callMeta(c, FMT), [Model.quietLine(v, FMT)])
      for (const w of words) if (w && w.key !== "") assert.ok(w.key in cat, n + ": " + w.key)
    }
    for (const j of v.watchdog.bay.jacks) {
      const words = [Model.ticketWord(j, NOW_S).word, Model.jackNote(j)].concat(Model.patchCaption(j), Model.deviceMeta(j, FMT))
      for (const w of words) if (w && w.key !== "") assert.ok(w.key in cat, n + ": " + w.key)
    }
  }
})

// ---- a word, said ----------------------------------------------------------

test("sayWord fills %1, %2 from the arguments as they are: $&, $1 and %2 in a name stay a name", () => {
  const t = (k) => ({ a: "Flip %1 of %2", b: "%1 and again %1", c: "Left %3 %1", d: "No placeholders", e: "50% of %1" })[k]
  assert.equal(Model.sayWord({ key: "a", args: ["x", 7] }, t), "Flip x of 7")
  // replace() with a string would read these; none of them is a placeholder here
  for (const name of ["$&", "$'", "$`", "$1", "a$$b", "$<n>"]) assert.equal(Model.sayWord({ key: "a", args: [name, "z"] }, t), "Flip " + name + " of z", name)
  // one pass: an argument that looks like the next placeholder is not filled again
  assert.equal(Model.sayWord({ key: "a", args: ["%2", "z"] }, t), "Flip %2 of z")
  assert.equal(Model.sayWord({ key: "a", args: ["%2 $& %1", "z"] }, t), "Flip %2 $& %1 of z")
  assert.equal(Model.sayWord({ key: "b", args: ["q"] }, t), "q and again q")
  assert.equal(Model.sayWord({ key: "c", args: ["1"] }, t), "Left %3 1", "a placeholder with no argument stays")
  assert.equal(Model.sayWord({ key: "d", args: ["unused"] }, t), "No placeholders")
  assert.equal(Model.sayWord({ key: "e", args: ["x"] }, t), "50% of x", "a percent sign that is no placeholder is left")
  assert.equal(Model.sayWord({ key: "a" }, t), "Flip %1 of %2", "no arguments")
  // a literal word is its text, whatever it holds
  assert.equal(Model.sayWord(Model.lit("Sam's $& phone"), t), "Sam's $& phone")
  assert.equal(Model.sayWord({ key: "" }, t), "")
})

// ---- the tab's actions wait their turn -------------------------------------

test("queueAction: first in first out, one press once, the last label wins, a PIN never waits, a full queue refuses", () => {
  const A = mac(1), B = mac(2)
  const entry = (verb, args, opts) => ({ verb, args, opts: opts || {} })
  const keys = (q) => q.map((e) => e.verb + ":" + e.args.join(","))
  let r = Model.queueAction([], entry("patch", [A, "pass"]), "")
  assert.equal(r.took, true)
  r = Model.queueAction(r.queue, entry("gate", [A, 300]), "")
  r = Model.queueAction(r.queue, entry("label", [A, "Sam"]), "")
  assert.deepEqual(keys(r.queue), ["patch:" + A + ",pass", "gate:" + A + ",300", "label:" + A + ",Sam"], "in the order they came")
  // the same press again is one (the last one waiting, or the running one when nothing waits)
  const same = Model.queueAction(r.queue, entry("label", [A, "Sam"]), "")
  assert.equal(same.took, true)
  assert.equal(same.queue.length, 3)
  const run = Model.actionKey("forget", [B])
  assert.equal(Model.queueAction([], entry("forget", [B]), run).took, true)
  assert.deepEqual(Model.queueAction([], entry("forget", [B]), run).queue, [], "already being served")
  assert.equal(Model.queueAction([], entry("forget", [B]), "").queue.length, 1)
  // ... but not when something else waits behind it: pass, blocked, pass is three presses and the last one counts
  const flip = Model.queueAction(Model.queueAction([], entry("patch", [A, "blocked"]), Model.actionKey("patch", [A, "pass"])).queue, entry("patch", [A, "pass"]), Model.actionKey("patch", [A, "pass"]))
  assert.deepEqual(keys(flip.queue), ["patch:" + A + ",blocked", "patch:" + A + ",pass"])
  // a label for the device that has one waiting replaces its text, in its place
  const edited = Model.queueAction(r.queue, entry("label", [A, "Sam's phone"]), "")
  assert.deepEqual(keys(edited.queue), ["patch:" + A + ",pass", "gate:" + A + ",300", "label:" + A + ",Sam's phone"])
  const other = Model.queueAction(r.queue, entry("label", [B, "Kit"]), "")
  assert.equal(other.queue.length, 4, "another device's label is its own entry")
  assert.equal(Model.queueAction(r.queue, entry("label", [A, ""]), "").queue.length, 3, "clearing a label is an edit as well")
  // the queue passed in is never changed
  assert.deepEqual(keys(r.queue), ["patch:" + A + ",pass", "gate:" + A + ",300", "label:" + A + ",Sam"])
  // a PIN waits nowhere
  const pin = Model.queueAction([], entry("pin", ["set"], { secret: "1234", silent: true }), "")
  assert.deepEqual({ took: pin.took, n: pin.queue.length }, { took: false, n: 0 })
  assert.equal(Model.queueAction([], entry("pin", ["clear"]), "").took, true, "clearing the PIN carries no secret")
  // full: WD_QUEUE_MAX waiting, the next one is refused; a repeat or a label edit still fits
  let q = []
  for (let i = 0; i < Model.WD_QUEUE_MAX; i++) q = Model.queueAction(q, entry("gate", [mac(i + 10), 300]), "").queue
  assert.equal(q.length, Model.WD_QUEUE_MAX)
  assert.equal(Model.queueAction(q, entry("gate", [mac(99), 300]), "").took, false)
  assert.equal(Model.queueAction(q, entry("gate", [mac(Model.WD_QUEUE_MAX + 9), 300]), "").took, true, "the last one pressed again is the same press")
  // junk is refused
  assert.equal(Model.queueAction(undefined, null, "").took, false)
  assert.equal(Model.queueAction("x", { args: [] }, "").took, false)
  assert.deepEqual(Model.queueAction(undefined, entry("ack", [3]), "").queue.length, 1)
})

// ---- the watchdog page's stops (Phosphor) ------------------------------------

const devs = (n) => Model.holdOrder([], wd(n).bay.jacks).map((m) => "dev:" + m)

test("Esc: the older steps, then the PIN, the default's confirm, the detail, then the panel closes", () => {
  const e = Model.escapeStep
  const all = { armed: true, asked: true, confirm: true, password: true, pin: true, flip: true, ticket: true }
  const order = []
  for (const k of ["armed", "asked", "confirm", "password", "pin", "flip", "ticket"]) { order.push(e(all)); delete all[k] }
  order.push(e(all))
  assert.deepEqual(order, ["disarm", "unask", "confirm", "password", "pin", "flip", "ticket", "close"])
  assert.equal(e({ ticket: { kind: "device", mac: mac(1) } }), "ticket", "a ticket object counts")
  assert.equal(e({ pinOpen: true }), "pin")
  assert.equal(e({ ticket: null, flip: false, pin: false }), "close")
})

test("the list at rest: Dismiss all and the alerts newest first, every device in the held order, the default, the PIN", () => {
  const rows = rowsOf(view("watchdog-rest"))
  assert.deepEqual(ids(rows), ["queue", "call:1", "call:2"].concat(devs("rest"), ["normal", "pin"]))
  assert.deepEqual(row(rows, "queue").items, ["dismissall"])
  assert.deepEqual(row(rows, "call:1").items, ["open"])
  assert.deepEqual(row(rows, devs("rest")[0]).items, ["open"])
  assert.deepEqual(row(rows, "normal").items, ["key"])
  assert.deepEqual(row(rows, "pin").items, ["change", "clear"], "a PIN is set")
  assert.deepEqual(ids(rowsOf(view("watchdog-arp"))).slice(0, 4), ["queue", "call:3", "call:1", "call:2"], "the ARP spoof among them, newest first")
})

test("the list when calm: no alerts, no Dismiss all; Set without a PIN", () => {
  assert.deepEqual(ids(rowsOf(view("watchdog-calm"))), devs("calm").concat(["normal", "pin"]))
  assert.deepEqual(row(rowsOf(edited("calm", (r) => { r.watchdog.pinSet = false })), "pin").items, ["set"])
})

test("the default's confirm sits under it; the PIN row while its field is open", () => {
  const rows = rowsOf(view("watchdog-n30"), { flip: true })
  const at = ids(rows).indexOf("normal")
  assert.equal(ids(rows)[at + 1], "flip")
  assert.deepEqual(row(rows, "flip").items, ["flip", "cancel"])
  assert.equal(ids(rowsOf(view("watchdog-rest"))).includes("flip"), false)
  const pin = rowsOf(view("watchdog-rest"), { pinOpen: true })
  assert.equal(ids(pin)[ids(pin).length - 1], "pin")
  assert.deepEqual(row(pin, "pin").items, ["set", "cancel"])
})

test("a device's page: label, patch, gate, Mark known; an open gate offers Block again alone", () => {
  const rows = rowsOf(view("watchdog-n30"), { ticket: { kind: "device", mac: jackOf("n30", "·216").mac, alertId: null } })
  assert.deepEqual(ids(rows), ["label", "patch", "gate", "tactions"])
  assert.deepEqual(row(rows, "label").items, ["edit"])
  assert.deepEqual(row(rows, "patch").items, ["blocked", "pass"])
  assert.deepEqual(row(rows, "gate").items, ["300", "1800", "3600"])
  assert.deepEqual(row(rows, "tactions").items, ["know"], "a new device is marked known")
  const open = rowsOf(view("watchdog-rest"), { ticket: { kind: "device", mac: jackOf("rest", "·23").mac, alertId: null } })
  assert.deepEqual(row(open, "gate").items, ["shut"])
  assert.deepEqual(row(open, "tactions").items, ["forget"])
  const ctx = { view: "watchdog", ticket: { kind: "device", mac: jackOf("rest", "·23").mac, alertId: null }, order: Model.holdOrder([], wd("rest").bay.jacks) }
  assert.deepEqual(row(Model.focusRows(view("watchdog-rest"), Object.assign({ nowS: NOW_S + 900 }, ctx)), "gate").items, ["300", "1800", "3600"], "a gate that ran out reads as shut")
})

test("the watchdog cursor starts on the first alert or device, or a detail's first stop; never on Dismiss all", () => {
  for (const n of FIXTURES) {
    for (const ticket of [null, { kind: "device", mac: wd(n).bay.jacks[0].mac, alertId: null }, { kind: "alert", mac: null, alertId: 1 }]) {
      const rows = rowsOf(view("watchdog-" + n), { ticket })
      const c = Model.initialCursor(rows, "watchdog")
      assert.notEqual(c.row, "queue", n)
      if (!ticket && rows.length) assert.ok(/^(call:|dev:|normal)/.test(c.row), n + " " + c.row)
      if (ticket && ticket.kind === "device") assert.equal(c.row, "label", n)
      for (const r of rows) assert.ok(r.items.length >= 1, n + " " + r.id)
      assert.equal(new Set(ids(rows)).size, rows.length, n + ": row ids are unique")
    }
  }
})

test("the other pages' rows do not change with a watchdog", () => {
  assert.deepEqual(ids(Model.focusRows(view("watchdog-rest"), { view: "dns" })).slice(0, 2), ["choice:pihole", "choice:auto"])
  assert.deepEqual(ids(Model.focusRows(view("watchdog-rest"), { view: "route" }))[0], "route")
})
