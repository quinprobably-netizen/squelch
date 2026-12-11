pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons as Commons
import "../lib/qathode"
import "../components"
import "../Model.js" as Model

// WI-FI: the radio, the line in use (its numbers, Disconnect, share as a QR
// code, a speed test), Scan, and the networks nearby, strongest first. Enter
// on a network joins it (asking for the passphrase in place when it needs
// one) or leaves the one in use; Delete or a right click on a saved one asks
// to forget it, and Enter on that row, or Delete again, answers.
Column {
  id: page

  required property var hub
  readonly property var view: hub.view
  readonly property var card: Model.connectionCard(view, hub.formatNumber)
  readonly property bool cardArmed: card.uuid !== "" && hub.armedUuid === card.uuid

  spacing: Commons.Style.spacing.sm

  // Rows that are not cursor stops line up with the ones that are.
  readonly property int inset: Commons.Style.space(10)

  function t(key) { return hub.t(key) }

  // The four signal bars as text: lit ones in phosphor, the rest in track.
  component Bars: Row {
    id: bars
    property int lit: 0
    Txt { text: "▂▄▆█".substring(0, bars.lit); color: Phos.phosphor }
    Txt { text: "▂▄▆█".substring(bars.lit); color: Phos.track }
  }

  Stop {
    width: page.width
    hub: page.hub
    row: "radio"
    live: page.view.radio.hwEnabled
    Kv {
      width: parent.width
      label: page.t("wifi.radio")
      value: !page.view.radio.hwEnabled ? page.t("wifi.radioBlocked")
        : page.hub.pending.radio === "on" ? page.t("wifi.turningOn")
        : page.hub.pending.radio === "off" ? page.t("wifi.turningOff")
        : (page.view.radio.wifiEnabled ? page.t("wifi.on") : page.t("wifi.off"))
      valueColor: page.view.radio.wifiEnabled ? Phos.ok : Phos.inkDim
    }
  }

  // ------------------------------------------------------ the line in use
  Column {
    id: cardBlock
    visible: page.card.kind === "wifi" || page.card.kind === "ethernet"
    width: page.width
    spacing: Commons.Style.spacing.xs

    Rule {
      width: page.width

      // A right click on the card asks to forget the line in use, as Delete
      // does with the cursor on it. It hangs off the card's top rule, sized
      // to the card, so the column does not place it.
      MouseArea {
        width: cardBlock.width
        height: cardBlock.height
        enabled: page.card.uuid !== ""
        acceptedButtons: Qt.RightButton
        hoverEnabled: true
        onClicked: {
          page.hub.setCursor("card", 0)
          page.hub.armForgetUuid(page.card.uuid)
        }
      }
    }

    Row {
      x: page.inset
      spacing: Commons.Style.spacing.md
      Mark { tone: page.card.urgent ? "fault" : "ok" }
      GlowText {
        text: page.card.kind === "wifi" ? page.card.title : page.t("header.ethernet")
        color: Phos.phosphor
      }
      Txt {
        visible: page.hub.header.status.length > 0
        text: page.hub.header.status.map(function(p) {
          return p.k === "state" ? page.t("header.state." + p.key) : p.text
        }).join(" · ")
        color: page.card.urgent ? Phos.fault : Phos.inkDim
      }
    }

    Repeater {
      model: page.card.rows
      Kv {
        required property var modelData
        x: page.inset
        width: page.width - page.inset
        label: page.t("card.k." + modelData.k)
        value: modelData.key !== "" ? page.t(modelData.key) : modelData.v
      }
    }

    // Forget the line in use: asked with Delete on its card.
    Txt {
      x: page.inset
      visible: page.cardArmed
      text: page.t("net.forgetQ")
      color: Phos.fault
    }

    Row {
      x: page.inset
      visible: page.hub.rows.some(function(r) { return r.id === "card" })
      spacing: Commons.Style.spacing.lg
      Repeater {
        model: {
          var i = Model.rowIndex(page.hub.rows, "card")
          return i < 0 ? [] : page.hub.rows[i].items
        }
        StopButton {
          required property string modelData
          required property int index
          hub: page.hub
          row: "card"
          item: index
          text: modelData === "disconnect"
            ? (page.hub.pending.disconnecting ? page.t("net.caption.disconnecting") : page.t("net.disconnect"))
            : (modelData === "qr" ? page.t("wifi.shareQr") : page.t("wifi.speedTest"))
        }
      }
    }
  }

  Txt {
    visible: page.hub.netNote !== ""
    width: page.width
    wrapMode: Text.Wrap
    maximumLineCount: 2
    text: page.hub.netNote
    color: Phos.fault
  }

  Rule { width: page.width }

  // ------------------------------------------------------------- nearby
  Stop {
    width: page.width
    hub: page.hub
    row: "scan"
    live: page.view.radio.wifiEnabled
    Item {
      width: parent.width
      height: scanButton.implicitHeight
      Caps {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width - scanButton.width
        text: page.hub.nearbyTitle
      }
      StopButton {
        id: scanButton
        anchors.right: parent.right
        hub: page.hub
        row: "scan"
        letter: "r"
        actionEnabled: page.view.radio.wifiEnabled && !page.view.scan.running
        text: page.view.scan.running ? page.t("net.scanning") : page.t("wifi.scan")
      }
    }
  }

  Txt {
    visible: !page.view.radio.wifiEnabled || page.hub.netList.length === 0
    leftPadding: page.inset
    text: !page.view.radio.wifiEnabled ? page.t("net.radioOff") : (page.view.scan.running ? page.t("net.scanning") : page.t("net.none"))
    color: Phos.inkDim
  }

  Repeater {
    model: page.view.radio.wifiEnabled ? page.hub.netList : []

    Stop {
      id: netRow
      required property var modelData
      required property int index
      readonly property var net: modelData
      readonly property bool armed: net.uuid !== "" && page.hub.armedUuid === net.uuid
      readonly property bool pwOpen: page.hub.passwordFor === net.id
      readonly property var caption: Model.rowCaption(net, page.hub.captionContext)
      readonly property string captionText: {
        switch (caption.key) {
        case "": return ""
        case "text": return caption.text
        default: return page.t("net.caption." + caption.key)
        }
      }

      width: page.width
      hub: page.hub
      row: "net:" + index
      onRightClicked: if (net.uuid !== "") page.hub.armForget(index)

      Item {
        width: parent.width
        height: name.implicitHeight

        Row {
          id: lead
          spacing: Commons.Style.spacing.md
          Bars { lit: Model.signalBars(netRow.net.signal) }
          Txt {
            id: name
            width: Math.min(implicitWidth, netRow.width - netRow.gutter - lead.x - tail.width - Commons.Style.space(70))
            text: netRow.net.hidden ? page.t("net.hidden") : netRow.net.ssid
            color: netRow.net.hidden ? Phos.inkDim : Phos.ink
          }
          Txt {
            text: Model.bandChip(netRow.net.band, netRow.net.frequencyMhz)
            color: Phos.inkDim
            font.pixelSize: Commons.Style.font.caption
            anchors.verticalCenter: name.verticalCenter
          }
        }

        Txt {
          id: tail
          anchors.right: parent.right
          text: netRow.armed ? page.t("net.forgetQ") : (netRow.captionText !== "" ? netRow.captionText : (Model.showLock(netRow.net) ? page.hub.glyphs.lock : ""))
          color: netRow.armed || netRow.caption.tone === "urgent" ? Phos.fault : (netRow.caption.tone === "accent" ? Phos.phosphor : Phos.inkDim)
        }
      }

      // The passphrase, asked in place. It has the keys while it is open:
      // Enter joins, Esc puts the row back. Nothing keeps what was typed.
      Column {
        visible: netRow.pwOpen
        width: parent.width
        spacing: Commons.Style.spacing.xs

        Row {
          spacing: Commons.Style.spacing.md
          Field {
            id: pass
            objectName: "squelchPassphrase"
            width: netRow.width - netRow.gutter - joinButton.width - Commons.Style.spacing.md - Commons.Style.space(6)
            password: true
            placeholder: page.t("net.passphrase")
            onAccepted: page.hub.submitPassword(pass)
            onEscaped: page.hub.cancelPassword()
            onVisibleChanged: if (visible) Qt.callLater(pass.takeKeys); else pass.text = ""
            Component.onDestruction: pass.text = ""
          }
          ActionButton {
            id: joinButton
            anchors.verticalCenter: pass.verticalCenter
            key: ""
            text: page.t("net.join")
            actionEnabled: pass.text.length > 0
            onClicked: page.hub.submitPassword(pass)
          }
        }
        Txt {
          visible: page.hub.passwordError !== ""
          text: page.hub.passwordError
          color: Phos.fault
        }
      }
    }
  }
}
