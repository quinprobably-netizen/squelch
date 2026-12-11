pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons as Commons
import "../lib/qathode"
import "../components"
import "../Model.js" as Model

// ROUTE: the switchboard. Where a DNS query goes from this PC, drawn as
// jacks patched left to right (Model.routeModel): THIS PC, the access point
// or the wire, the Pi-hole, the resolver beyond. A solid line carries
// queries, a dashed one is broken, a dotted one idle. Each jack that leads
// somewhere is a cursor stop and opens its page. Under the drawing: the line's
// state in words, the one fix it offers, the day's queries, pause, the address.
Column {
  id: page

  required property var hub
  readonly property var view: hub.view
  readonly property var model: Model.routeModel(view, hub.nowS, hub.pending)
  readonly property var info: hub.hero
  readonly property var today: view.pihole.today

  spacing: Commons.Style.spacing.md

  // Rows that are not cursor stops line up with the ones that are.
  readonly property int inset: Commons.Style.space(10)

  function t(key) { return hub.t(key) }

  // ---------------------------------------------------------- the drawing
  Item {
    id: board
    width: page.width
    height: Commons.Style.space(96)

    readonly property var nodes: page.model.nodes
    readonly property int count: Math.max(1, nodes.length)
    readonly property real col: width / 4
    readonly property real boxW: Commons.Style.space(40)
    readonly property real boxH: Commons.Style.space(30)
    readonly property real boxY: Commons.Style.space(18)
    readonly property real midY: boxY + boxH / 2

    function slot(id) {
      var order = ["pc", "ap", "ph", "up"]
      var at = order.indexOf(id)
      return at < 0 ? 3 : at
    }
    function boxX(id) { return slot(id) * col + (col - boxW) / 2 }
    function lineColor(l) {
      if (l.state === "stalled") return Phos.fault
      if (l.state === "dim" || l.tone === "dim") return Phos.track
      return page.hub.toneColor(l.tone)
    }
    function linePattern(l) {
      if (l.state === "stalled") return "dashed"
      if (l.state === "dim" || l.state === "dashed") return "dotted"
      return "solid"
    }

    // The patch lines, under the jacks: a line that skips the Pi-hole's jack
    // runs behind it.
    Repeater {
      model: page.model.links
      DashLine {
        id: patch
        required property var modelData
        readonly property bool toEnd: modelData.b === "end"
        x: board.boxX(modelData.a) + board.boxW
        width: (toEnd ? board.width : board.boxX(modelData.b)) - x
        y: board.midY - Math.floor(thickness / 2)
        height: thickness
        thickness: modelData.state === "flow" && !modelData.thin ? 2 : 1
        pattern: board.linePattern(modelData)
        color: board.lineColor(modelData)
      }
    }

    Repeater {
      model: board.nodes
      Item {
        id: jack
        required property var modelData
        readonly property var node: modelData
        readonly property int stopAt: page.hub.routeStops.indexOf(node.id)
        readonly property bool current: stopAt >= 0 && page.hub.has("route", stopAt)
        readonly property color tone: node.tone === "dim" ? Phos.inkDim : page.hub.toneColor(node.tone)
        x: board.slot(node.id) * board.col
        width: board.col
        height: board.height

        onCurrentChanged: if (current && !page.hub.cursorPointer) page.hub.ensureCursorVisible(jack)

        Caps {
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          text: page.t("route.cap." + (jack.node.id === "ap" && jack.node.glyph === "wire" ? "wire" : jack.node.id))
          color: jack.current ? Phos.phosphor : Phos.inkDim
        }

        Rectangle {
          id: box
          x: (parent.width - width) / 2
          y: board.boxY
          width: board.boxW
          height: board.boxH
          color: jack.current ? Phos.surface : Phos.ground
          border.width: 1
          border.color: jack.current ? Phos.phosphor : (jack.node.tone === "dim" ? Phos.track : jack.tone)

          GlowText {
            anchors.centerIn: parent
            text: Model.nodeGlyph(jack.node.glyph)
            color: jack.tone
            font.pixelSize: Commons.Style.font.body + 2
          }
        }

        // A cross or a mark on the jack (unreachable, not set up).
        Txt {
          visible: jack.node.mark !== "" && nodeLabel.text.indexOf(jack.node.mark) < 0
          anchors.right: box.right
          anchors.rightMargin: -width / 2
          y: box.y - height / 2
          text: jack.node.mark
          color: page.hub.toneColor(jack.node.tone === "dim" ? "warning" : jack.node.tone)
          font.pixelSize: Commons.Style.font.caption
        }

        // How many alerts wait, or saved networks skip the Pi-hole.
        Txt {
          visible: jack.node.badge !== null
          anchors.left: box.right
          anchors.leftMargin: Commons.Style.space(2)
          y: box.y - height / 3
          text: jack.node.badge ? String(jack.node.badge.n) : ""
          color: jack.node.badge ? page.hub.toneColor(jack.node.badge.tone) : Phos.ink
          font.pixelSize: Commons.Style.font.caption
        }

        Txt {
          id: nodeLabel
          y: box.y + box.height + Commons.Style.spacing.xs
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          text: page.hub.say(jack.node.label)
          color: jack.node.tone === "dim" ? Phos.inkDim : Phos.ink
        }

        Txt {
          anchors.top: nodeLabel.bottom
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          text: jack.node.stat ? page.hub.say(jack.node.stat) : ""
          color: jack.node.statTone !== "" ? page.hub.toneColor(jack.node.statTone) : Phos.inkDim
          font.pixelSize: Commons.Style.font.caption
        }

        MouseArea {
          anchors.fill: parent
          enabled: jack.stopAt >= 0
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onPositionChanged: function(mouse) { page.hub.hoverCursor(jack, mouse, "route", jack.stopAt) }
          onClicked: page.hub.openRouteNode(jack.node.id)
        }
      }
    }
  }

  // A second line out of the Pi-hole's jack: the fallback resolver it failed
  // over to, or what skips it.
  Txt {
    visible: page.model.branch !== null
    width: page.width
    leftPadding: board.col + board.col / 2
    text: page.model.branch ? "└─ " + page.hub.say(page.model.branch.label) : ""
    color: page.model.branch ? page.hub.toneColor(page.model.branch.tone) : Phos.ink
  }

  Txt {
    visible: page.model.note !== null
    width: page.width
    wrapMode: Text.Wrap
    maximumLineCount: 2
    leftPadding: page.inset
    text: page.model.note ? page.hub.say(page.model.note) : ""
    color: page.model.note ? page.hub.toneColor(page.model.note.tone) : Phos.ink
  }

  Rule { width: page.width }

  // ---------------------------------------------------- the line in words
  Row {
    x: page.inset
    width: page.width - page.inset
    spacing: Commons.Style.spacing.md

    GlowText {
      id: stateWord
      text: {
        switch (page.info.kind) {
        case "pihole": return page.t("hero.pihole")
        case "paused": return page.info.pauseS > 0 ? page.t("hero.paused").arg(Model.formatCountdown(page.info.pauseS)) : page.t("hero.pausedPlain")
        case "degraded": return page.t("hero.degraded")
        case "fallback": return page.t("hero.fallback").arg(page.t("fallback." + page.info.fallback))
        case "bypassed": return page.t("hero.bypassed")
        case "unreachable": return page.t("hero.unreachable")
        case "none": return page.t("hero.none")
        case "checking": return page.t("hero.checking")
        case "custom": return page.t("hero.custom")
        case "offline": return page.t("hero.offline")
        default: return page.t("hero.router")
        }
      }
      color: page.hub.toneColor(page.info.tone)
    }

    Repeater {
      model: {
        var out = []
        if (page.info.apiIssue !== "" && page.info.apiIssue !== "auth") out.push({ text: page.t("hero.api." + page.info.apiIssue), tone: "urgent" })
        if (page.info.blocking === "blocking") out.push({ text: page.t("hero.blocking"), tone: "dim" })
        else if (page.info.blocking === "notBlocking") out.push({ text: page.t("hero.notBlocking"), tone: "urgent" })
        return out
      }
      Txt {
        required property var modelData
        anchors.verticalCenter: stateWord.verticalCenter
        text: modelData.text
        color: page.hub.toneColor(modelData.tone)
      }
    }
  }

  // The one fix the line offers.
  Stop {
    visible: page.info.action !== ""
    width: page.width
    hub: page.hub
    row: "hero"
    StopButton {
      hub: page.hub
      row: "hero"
      text: {
        switch (page.info.action) {
        case "setup": return page.t("hero.setup")
        case "signin": return page.t("hero.signIn")
        case "usepihole": return page.t("hero.usePihole")
        case "pin": return page.t("hero.pinLink")
        default: return ""
        }
      }
    }
  }

  Stop {
    visible: page.hub.rows.some(function(r) { return r.id === "portal" })
    width: page.width
    hub: page.hub
    row: "portal"
    StopButton { hub: page.hub; row: "portal"; text: page.t("route.portal") }
  }

  // The day's numbers (old, and saying how old, while the link is down).
  Column {
    visible: page.view.pihole.configured && page.today.total > 0
    x: page.inset
    width: page.width - page.inset
    spacing: Commons.Style.spacing.xs

    Kv {
      width: parent.width
      label: page.t("route.queries")
      value: Model.formatCount(page.today.total, page.hub.formatInt) + (page.hub.statsAgeText !== "" ? " · " + page.hub.statsAgeText : "")
      valueColor: page.info.frozen ? Phos.inkDim : Phos.ink
    }
    Kv {
      width: parent.width
      label: page.t("route.blocked")
      value: Model.formatPercent(page.today.percent)
      meter: true
      fraction: Math.max(0, Math.min(1, page.today.percent / 100))
      meterState: page.info.kind === "paused" ? "warn" : ""
    }
  }

  Stop {
    width: page.width
    hub: page.hub
    row: "pause"
    live: page.hub.chip.enabled
    opacity: live ? 1 : 0.45
    StopButton {
      hub: page.hub
      row: "pause"
      letter: "p"
      actionEnabled: page.hub.chip.enabled
      // The countdown is in the glance and the line's state already.
      text: page.hub.chip.mode === "resume" ? page.t("pause.resumePlain") : page.t("pause.start")
    }
  }

  Stop {
    width: page.width
    hub: page.hub
    row: "ip"
    live: page.view.link.ip4 !== ""
    Kv {
      width: parent.width
      label: page.t("route.address")
      value: page.hub.copied ? page.t("footer.copied") : (page.view.link.ip4 !== "" ? page.view.link.ip4 : "—")
      valueColor: page.hub.copied ? Phos.ok : Phos.ink
    }
  }
}
