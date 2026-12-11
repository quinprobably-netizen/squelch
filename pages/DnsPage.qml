pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons as Commons
import "../lib/qathode"
import "../components"
import "../Model.js" as Model

// DNS: the resolver chain top to bottom (this PC, systemd-resolved, the
// Pi-hole and the resolvers it forwards to; a bypass or the fallback hangs
// off the trunk), the choice of resolver as radio rows, what skips the
// Pi-hole and Pin, the failover, the certificate, the admin page.
Column {
  id: page

  required property var hub
  readonly property var view: hub.view
  readonly property var chain: Model.chainModel(view, hub.nowS)
  readonly property var leaks: hub.leaks
  readonly property bool hasPihole: view.pihole.configured

  spacing: Commons.Style.spacing.sm

  // Rows that are not cursor stops line up with the ones that are.
  readonly property int inset: Commons.Style.space(10)

  function t(key) { return hub.t(key) }

  // ------------------------------------------------------------ the chain
  Column {
    x: page.inset
    width: page.width - page.inset
    spacing: 0

    Repeater {
      model: page.chain.nodes

      Item {
        id: hop
        required property var modelData
        required property int index
        readonly property var node: modelData
        readonly property real indent: node.depth > 0 ? Commons.Style.space(22) : 0
        readonly property real glyphX: indent + Commons.Style.space(4)
        width: page.width - page.inset
        height: hopLabel.implicitHeight + (countsLine.visible ? countsLine.implicitHeight : 0) + (index > 0 ? Commons.Style.space(10) : 0)

        // The line into this hop: solid while it carries queries, dashed
        // when it is broken, dotted when idle.
        DashLine {
          visible: hop.index > 0
          x: hop.glyphX + Commons.Style.space(5)
          y: 0
          width: 1
          height: Commons.Style.space(10)
          vertical: true
          pattern: hop.node.via === "stalled" ? "dashed" : (hop.node.via === "flow" ? "solid" : "dotted")
          color: hop.node.via === "stalled" ? Phos.fault : (hop.node.viaTone === "dim" || hop.node.via === "dim" ? Phos.track : page.hub.toneColor(hop.node.viaTone))
        }
        Txt {
          visible: hop.node.depth > 0
          x: Commons.Style.space(9)
          y: hop.index > 0 ? Commons.Style.space(10) : 0
          text: "└─"
          color: Phos.track
        }

        Row {
          y: hop.index > 0 ? Commons.Style.space(10) : 0
          x: hop.glyphX
          width: hop.width - x
          spacing: Commons.Style.spacing.md

          GlowText {
            text: Model.nodeGlyph(hop.node.glyph)
            color: hop.node.tone === "dim" ? Phos.inkDim : page.hub.toneColor(hop.node.tone)
          }
          Txt {
            id: hopLabel
            text: page.hub.say(hop.node.label)
            color: hop.node.tone === "dim" ? Phos.inkDim : Phos.ink
          }
          Txt {
            visible: hop.node.sub !== null
            text: hop.node.sub ? page.hub.say(hop.node.sub) : ""
            color: Phos.inkDim
          }
        }

        Txt {
          anchors.right: parent.right
          y: hop.index > 0 ? Commons.Style.space(10) : 0
          text: hop.node.stat ? page.hub.say(hop.node.stat) : ""
          color: hop.node.statTone !== "" ? page.hub.toneColor(hop.node.statTone) : Phos.inkDim
        }

        Txt {
          id: countsLine
          visible: hop.node.counts !== null
          x: hop.glyphX + Commons.Style.space(22)
          y: hopLabel.y + hopLabel.implicitHeight + (hop.index > 0 ? Commons.Style.space(10) : 0)
          text: hop.node.counts ? hop.node.counts.map(function(c) {
            return page.t("chain.counts." + c.key) + " " + Model.formatCount(c.n, page.hub.formatInt)
          }).join(" · ") : ""
          color: Phos.inkDim
          font.pixelSize: Commons.Style.font.caption
        }
      }
    }
  }

  Rule { width: page.width }

  // ------------------------------------------------------ the resolver
  Caps { text: page.t("dns.resolver") }

  Repeater {
    model: page.hub.choices

    Stop {
      id: choice
      required property var modelData
      readonly property var c: modelData
      width: page.width
      hub: page.hub
      row: "choice:" + c.id

      Item {
        width: parent.width
        height: choiceName.implicitHeight
        Row {
          spacing: Commons.Style.spacing.md
          Mark { tone: choice.c.lit === "on" ? "ok" : (choice.c.lit === "warn" ? "warn" : "off") }
          Txt {
            id: choiceName
            text: page.t("dns." + choice.c.id)
            color: choice.c.lit === "off" ? Phos.ink : Phos.phosphor
          }
        }
        Txt {
          anchors.right: parent.right
          text: {
            if (choice.c.id === "pihole") {
              if (!choice.c.configured) return page.t("dns.setupTag")
              return choice.c.warn ? page.t("dns.fallbackTag") : choice.c.detail
            }
            return page.t("dns.autoDetail")
          }
          color: choice.c.warn ? Phos.warn : Phos.inkDim
        }
      }
    }
  }

  // Somebody else's resolver lights neither choice: say whose.
  Txt {
    visible: page.hub.tiles.custom !== null
    leftPadding: page.inset
    text: page.hub.tiles.custom ? page.t("dns.custom").arg(page.hub.tiles.custom.join(", ")) : ""
    color: Phos.warn
  }

  // The inline question: leaving the Pi-hole, or replacing DNS set by hand.
  Column {
    visible: page.hub.confirm.open
    width: page.width
    spacing: Commons.Style.spacing.xs
    Txt {
      leftPadding: page.inset
      width: page.width
      wrapMode: Text.Wrap
      maximumLineCount: 2
      text: page.hub.confirm.kind === "leave" ? page.t("dns.leaveQ") : page.t("dns.replaceQ").arg(page.hub.confirm.servers)
      color: Phos.warn
    }
    Row {
      x: page.inset
      spacing: Commons.Style.spacing.lg
      StopButton {
        hub: page.hub
        row: "confirm"
        item: 0
        text: page.hub.confirm.kind === "leave" ? page.t("dns.leaveYes") : page.t("dns.replace")
      }
      StopButton { hub: page.hub; row: "confirm"; item: 1; text: page.t("dns.cancel") }
    }
  }

  Txt {
    visible: page.hub.dnsNote.text !== ""
    leftPadding: page.inset
    width: page.width
    wrapMode: Text.Wrap
    maximumLineCount: 3
    text: page.hub.dnsNote.text
    color: page.hub.toneColor(page.hub.dnsNote.tone)
  }

  // ------------------------------------------------------------- leaks
  Column {
    visible: page.leaks.bypass !== null || page.leaks.profiles !== null
    width: page.width
    spacing: Commons.Style.spacing.xs

    Rule { width: page.width }
    Caps { text: page.t("leak.title") }

    Stop {
      visible: page.leaks.bypass !== null
      width: page.width
      hub: page.hub
      row: "bypass"
      Item {
        width: parent.width
        height: bypassText.implicitHeight
        Row {
          spacing: Commons.Style.spacing.md
          Mark { tone: "fault" }
          Txt {
            id: bypassText
            width: page.width - Commons.Style.space(110)
            text: page.hub.leakExtra === null ? page.t("leak.unpinned")
              : page.t("leak.also" + (page.hub.leakExtra.viaRa ? "Ra" : "")).arg(page.hub.leakExtra.who)
            color: Phos.fault
          }
        }
        StopButton { anchors.right: parent.right; hub: page.hub; row: "bypass"; text: page.t("leak.pin") }
      }
    }

    Repeater {
      model: page.leaks.profiles !== null ? page.leaks.profiles.items : []
      Stop {
        id: leak
        required property var modelData
        required property int index
        width: page.width
        hub: page.hub
        row: "leak:" + index
        live: modelData.uuid !== ""
        Item {
          width: parent.width
          height: leakText.implicitHeight
          Row {
            spacing: Commons.Style.spacing.md
            Mark { tone: "warn" }
            Txt {
              id: leakText
              width: page.width - Commons.Style.space(110)
              text: leak.modelData.where + (leak.modelData.detail !== "" ? " · " + leak.modelData.detail : "")
            }
          }
          StopButton {
            visible: leak.live
            anchors.right: parent.right
            hub: page.hub
            row: "leak:" + leak.index
            text: page.t("leak.pin")
          }
        }
      }
    }

    Stop {
      visible: page.leaks.profiles !== null && page.leaks.profiles.uuids.length > 1
      width: page.width
      hub: page.hub
      row: "pinall"
      StopButton { hub: page.hub; row: "pinall"; text: page.t("leak.pinAll") }
    }
  }

  // ---------------------------------------------------------- failover
  Column {
    visible: page.hasPihole
    width: page.width
    spacing: Commons.Style.spacing.xs

    Rule { width: page.width }
    Caps { text: page.t("failover.title") }
    Kv {
      x: page.inset
      width: page.width - page.inset
      label: page.t("failover.state")
      value: page.hub.failoverText
      valueColor: page.hub.failoverActive ? Phos.warn : Phos.ink
    }
    Kv {
      visible: value !== ""
      x: page.inset
      width: page.width - page.inset
      label: page.t("failover.reason")
      value: page.view.dns.failover.reason
    }
    Kv {
      visible: page.view.pihole.tlsMismatch
      x: page.inset
      width: page.width - page.inset
      label: page.t("failover.tls")
      value: page.view.pihole.tlsMismatch ? page.t("hero.api.tls") : ""
      valueColor: Phos.warn
    }
  }

  Stop {
    visible: page.hasPihole && page.view.pihole.adminUrl !== ""
    width: page.width
    hub: page.hub
    row: "admin"
    StopButton { hub: page.hub; row: "admin"; text: page.t("dns.admin") }
  }
}
