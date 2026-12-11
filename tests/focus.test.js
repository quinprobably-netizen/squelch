"use strict"
const test = require("node:test")
const assert = require("node:assert/strict")
const { Model, view, state, NOW_MS } = require("./helpers.js")

const ids = (rows) => rows.map((r) => r.id)
const main = (name, ctx, pend) => Model.focusRows(view(name, pend), Object.assign({ view: "route" }, ctx || {}), pend)
const dns = (name, ctx, pend) => Model.focusRows(view(name, pend), Object.assign({ view: "dns" }, ctx || {}), pend)
const wifi = (name) => Model.focusRows(view(name), { view: "wifi" })

// ---- the main view -------------------------------------------------------

test("the hero is a stop only when its state has a corrective action", () => {
  assert.equal(ids(main("healthy")).includes("hero"), false)
  for (const n of ["unconfigured", "api-auth", "none", "bypassed", "ethernet-bypassed"]) {
    assert.equal(ids(main(n))[1], "hero", n)
    assert.deepEqual(main(n)[1].items, ["action"], n)
  }
  assert.equal(ids(main("unreachable")).includes("hero"), false, "unreachable only counts down")
  assert.equal(ids(main("fallback")).includes("hero"), false)
})

test("the cursor starts on the route of the main view, at the AP", () => {
  assert.deepEqual(Model.initialCursor(main("healthy"), "main"), { row: "route", item: 0 })
  const down = Model.effective(state("healthy"), Model.emptyPending(), 0, NOW_MS, true)
  assert.equal(Model.initialCursor(Model.focusRows(down, { view: "main" }), "main").row, "pause", "no route: the Pause tile")
})

// ---- the DNS view --------------------------------------------------------

// ---- the Wi-Fi view ------------------------------------------------------

test("a held key counts once", () => {
  const t = {}
  assert.equal(Model.freshGate(t, "esc", 1000, 80), true)
  assert.equal(Model.freshGate(t, "esc", 1030, 80), false)
  assert.equal(Model.freshGate(t, "esc", 1060, 80), false, "each press, fresh or not, restarts the gap")
  assert.equal(Model.freshGate(t, "esc", 1500, 80), true)
  assert.equal(Model.freshGate(t, "enter", 1500, 80), true)
})

// ---- pushing and popping the views ----------------------------------------

// ---- an armed Forget and the cursor ---------------------------------------

test("an armed Forget is under the cursor only on its own row, shown", () => {
  const nets = [{ uuid: "a" }, { uuid: "b" }, { uuid: "" }]
  const at = (row) => ({ row: row, item: 0 })
  assert.equal(Model.cursorUuid(at("net:1"), nets, "link"), "b")
  assert.equal(Model.cursorUuid(at("card"), nets, "link"), "link")
  assert.equal(Model.cursorUuid(at("scan"), nets, "link"), "")
  assert.equal(Model.cursorUuid(at("net:9"), nets, "link"), "")

  assert.equal(Model.cursorOnArmed("a", true, at("net:0"), nets, "link"), true)
  assert.equal(Model.cursorOnArmed("a", true, at("net:1"), nets, "link"), false, "moved to another network")
  assert.equal(Model.cursorOnArmed("a", true, at("scan"), nets, "link"), false)
  assert.equal(Model.cursorOnArmed("a", false, at("net:0"), nets, "link"), false, "no cursor on screen")
  assert.equal(Model.cursorOnArmed("a", true, at("net:0"), [nets[1], nets[0]], "link"), false, "the list reordered under it")
  assert.equal(Model.cursorOnArmed("link", true, at("card"), nets, "link"), true)
  assert.equal(Model.cursorOnArmed("", true, at("net:2"), nets, "link"), false, "nothing armed")
})

// ---- the route page ------------------------------------------------------

test("the route page, top to bottom: the route's nodes, pause, the address", () => {
  const rows = main("healthy")
  assert.deepEqual(ids(rows), ["route", "pause", "ip"])
  assert.deepEqual(rows[0].items, ["ap", "ph", "up"], "the route's nodes open the pages, left to right")
  assert.deepEqual(ids(main("portal")).slice(-3), ["portal", "pause", "ip"], "a portal's sign-in is a stop of its own")
})

test("the route's stops are the nodes that open a page: the AP, the Pi-hole's place, the resolver beyond", () => {
  assert.deepEqual(main("unconfigured").filter((r) => r.id === "route")[0].items, ["ap", "ph", "up"], "the ghost node opens DNS, and so does the resolver")
  assert.deepEqual(main("none").filter((r) => r.id === "route")[0].items, ["ap", "ph"], "the DNS node of no-DNS opens DNS; nothing is beyond it")
  assert.deepEqual(main("offline").filter((r) => r.id === "route")[0].items, ["ap"], "offline: the dim AP still opens Wi-Fi")
  assert.deepEqual(main("radio-off").filter((r) => r.id === "route")[0].items, ["ap"])
  assert.equal(Model.routeTarget(view("healthy"), "ap"), "wifi")
  assert.equal(Model.routeTarget(view("healthy"), "up"), "dns")
  assert.equal(Model.routeTarget(view("watchdog-rest"), "ph"), "watchdog", "with a watchdog the Pi-hole's jack opens it")
})

test("↑↓ walk the route page's stops one by one, along the route first, and stop at the ends", () => {
  const rows = main("healthy")
  let c = { row: "route", item: 0 }
  const seen = [c]
  for (let i = 0; i < 6; i++) { c = Model.stepFocus(rows, c, 1); seen.push(c) }
  assert.deepEqual(seen.map((s) => s.row + ":" + s.item), ["route:0", "route:1", "route:2", "pause:0", "ip:0", "ip:0", "ip:0"])
  assert.deepEqual(Model.stepFocus(rows, { row: "route", item: 0 }, -1), { row: "route", item: 0 })
})

test("a cursor on a row that went away lands nearby; one past its row's end comes back in", () => {
  const rows = main("healthy")
  assert.equal(Model.settleCursor(rows, { row: "net:9", item: 0 }, 1).row, rows[1].id)
  assert.deepEqual(Model.settleCursor(rows, { row: "route", item: 99 }, 0), { row: "route", item: 2 })
})

// ---- the Wi-Fi page ------------------------------------------------------

test("Wi-Fi page: the radio, the card's buttons, scan, then one stop per nearby network", () => {
  const rows = wifi("healthy")
  assert.deepEqual(ids(rows), ["radio", "card", "scan", "net:0", "net:1", "net:2", "net:3", "net:4"], "the one in use is the card, not a row")
  assert.deepEqual(rows[1].items, ["disconnect", "qr", "speed"])
  assert.deepEqual(Model.initialCursor(rows, "wifi"), { row: "scan", item: 0 })
  assert.deepEqual(ids(wifi("radio-off")), ["radio", "scan"], "no card without a connection")
  assert.deepEqual(wifi("ethernet")[1].items, ["speed"], "a wire has no Disconnect and no QR")
})

// ---- the DNS page --------------------------------------------------------

test("DNS page: the two resolver choices, then bypass, one stop per profile, Pin all, Admin", () => {
  assert.deepEqual(ids(dns("healthy")), ["choice:pihole", "choice:auto", "admin"])
  assert.deepEqual(dns("healthy")[0].items, ["pick"])
  assert.deepEqual(ids(dns("leaks")), ["choice:pihole", "choice:auto", "leak:0", "leak:1", "pinall", "admin"])
  assert.deepEqual(ids(dns("bypassed")), ["choice:pihole", "choice:auto", "bypass", "admin"])
})

test("DNS page: Pin all only for two or more, no Admin without a Pi-hole, the confirm sits under the choices", () => {
  assert.equal(Model.leakGroups(view("markup")).profiles.count, 1)
  assert.equal(ids(dns("markup")).includes("pinall"), false)
  assert.equal(ids(dns("unconfigured")).includes("admin"), false)
  const rows = dns("custom", { confirm: true })
  assert.deepEqual(ids(rows).slice(0, 4), ["choice:pihole", "choice:auto", "confirm", "admin"])
  assert.deepEqual(rows[2].items, ["replace", "cancel"])
  assert.deepEqual(Model.confirmCursor(rows), { row: "confirm", item: 1 }, "from the keyboard the confirm opens on Cancel")
})

test("no first stop changes the connection or DNS: Enter on it does nothing, or asks first", () => {
  const names = ["healthy", "paused", "degraded", "bypassed", "ethernet-bypassed", "leaks", "partial", "fallback", "custom",
    "none", "unconfigured", "unknown", "offline", "radio-off", "api-auth", "unreachable", "markup", "ethernet"]
  for (const n of names) {
    const v = view(n)
    for (const page of ["route", "dns", "wifi"]) {
      const c = Model.initialCursor(Model.focusRows(v, { view: page }), page)
      assert.notEqual(c.row, "radio", n + " " + page)
      assert.notEqual(c.row, "card", n + " " + page)
      assert.equal(c.row.indexOf("net:"), -1, n + " " + page)
      if (c.row === "choice:pihole") {
        const plan = Model.tapPlan("pihole", v)
        assert.ok(plan.action === "none" || plan.action === "setup" || v.dns.mode !== "pihole", n + ": Enter on the lit choice does nothing")
      }
    }
  }
})

test("the panel starts every opening on its first page with the cursor hidden", () => {
  const src = require("fs").readFileSync(require("path").join(__dirname, "..", "Panel.qml"), "utf8")
  assert.match(src, /page = Model\.firstPage\(view\)[\s\S]{0,120}cursorActive = false\s*\n\s*cursor = Model\.initialCursor\(rows, page\)/)
  assert.match(src, /function setPage\(next, viaPointer\)[\s\S]{0,400}cursorActive = false/, "every page change hides it again")
})
