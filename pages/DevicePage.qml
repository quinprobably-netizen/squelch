pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons as Commons
import "../lib/qathode"
import "../components"
import "../Model.js" as Model

// One device of the watchdog: its name (typed in place, sent when Enter is
// pressed or the field lets go of the keys, only if it changed; Esc takes the
// edit back), whether its ads are blocked, ads allowed for a while, and Mark
// known or Forget device (which asks twice). ‹ or Esc goes back to the list.
Column {
  id: page

  required property var hub
  readonly property var view: hub.view
  readonly property string mac: hub.wdTicket !== null && hub.wdTicket.kind === "device" ? hub.wdTicket.mac : ""
  readonly property var jack: Model.jackOf(view, mac)
  readonly property string name: jack ? jack.name : ""
  readonly property var word: jack ? Model.ticketWord(jack, hub.nowS) : null
  readonly property var gate: jack ? Model.gateRow(jack, hub.nowS) : null
  readonly property var note: jack ? Model.jackNote(jack) : null
  readonly property bool free: jack !== null && jack.patch !== "always" && jack.patch !== "fixed"

  spacing: Commons.Style.spacing.sm

  function t(key) { return hub.t(key) }
  function itemsOf(id) {
    var i = Model.rowIndex(hub.rows, id)
    return i < 0 ? [] : hub.rows[i].items
  }

  DetailHeader {
    width: page.width
    title: page.jack ? (page.jack.name !== "" ? page.jack.name : page.jack.tail) : ""
    tone: page.word === null ? "" : (page.word.kind === "pass" || page.word.kind === "gate" ? "warn" : "ok")
    subtitle: page.jack ? Model.deviceMeta(page.jack, page.hub.timeFmt).map(function(w) { return page.hub.say(w) }).join(" · ") : ""
    trailing: page.word ? page.hub.say(page.word.word) : ""
    onBack: page.hub.wdSetTicket(null)
  }

  Rule { width: page.width }

  // The name. The field holds what was sent last; only a change is sent.
  Stop {
    width: page.width
    hub: page.hub
    row: "label"
    Item {
      width: parent.width
      height: label.implicitHeight
      Caps {
        id: labelKey
        anchors.verticalCenter: parent.verticalCenter
        text: page.t("wd.ticket.label")
      }
      Field {
        id: label
        objectName: "squelchLabel"
        x: Commons.Style.space(70)
        width: parent.width - x
        placeholder: page.t("wd.label.placeholder")
        maximumLength: Model.LABEL_MAX
        inputMethodHints: Qt.ImhNoPredictiveText

        // What the Pi knows now (what was sent last, or what the field was
        // given): an edit is sent only when the text differs from it.
        property string sent: ""

        function sync() {
          text = page.name
          sent = text
        }
        // Sends the edit if there is one; if it is refused (busy) the field
        // shows the device's name again, so it never looks saved when it was
        // not sent.
        function commit() {
          if (text === sent) return
          var e = Model.labelEdit(sent, text)
          if (!e.changed) return
          if (page.hub.wdLabel(page.mac, text)) sent = e.text
          else sync()
        }

        Component.onCompleted: sync()
        onAccepted: {
          commit()
          page.hub.focusKeys()
        }
        onEditingChanged: {
          page.hub.wdFieldFocus("label", editing)
          if (!editing) commit()
        }
        onEscaped: {
          text = sent
          page.hub.focusKeys()
        }
      }
    }
  }

  Connections {
    target: page
    function onNameChanged() { if (!label.editing) label.sync() }
    function onMacChanged() { label.sync() }
  }
  Connections {
    target: page.hub
    function onWdLabelFocusRequested() {
      label.takeKeys()
      label.input.cursorPosition = label.input.length
    }
    function onWdCommitRequested() { if (label.editing) label.commit() }
    function onWdLabelFailed(mac) { if (mac === page.mac) label.sync() }
  }

  // A device nobody can change from here (the router, the Pi, one the Pi's
  // own settings decide) says so in place of the two rows below.
  Txt {
    visible: page.note !== null
    width: page.width
    wrapMode: Text.Wrap
    maximumLineCount: 3
    text: page.note ? page.hub.say(page.note) : ""
    color: Phos.inkDim
  }

  // Ads: blocked or allowed, for good.
  Stop {
    visible: page.free
    width: page.width
    hub: page.hub
    row: "patch"
    live: false
    Item {
      width: parent.width
      height: patchButtons.implicitHeight
      Caps { anchors.verticalCenter: parent.verticalCenter; text: page.t("wd.ticket.patch") }
      Row {
        id: patchButtons
        x: Commons.Style.space(70)
        spacing: Commons.Style.spacing.md
        Repeater {
          model: ["blocked", "pass"]
          Row {
            id: choice
            required property string modelData
            required property int index
            spacing: Commons.Style.spacing.md
            Mark {
              anchors.verticalCenter: parent.verticalCenter
              tone: page.jack && page.jack.patch === choice.modelData ? (choice.modelData === "pass" ? "warn" : "ok") : "off"
            }
            StopButton {
              hub: page.hub
              row: "patch"
              item: choice.index
              text: page.t(choice.modelData === "pass" ? "wd.rail.pass" : "wd.rail.blocked")
              actionEnabled: !page.hub.wdBusy
            }
          }
        }
      }
    }
    Txt {
      width: parent.width
      leftPadding: Commons.Style.space(70)
      wrapMode: Text.Wrap
      maximumLineCount: 2
      text: page.jack ? Model.patchCaption(page.jack).map(function(w) { return page.hub.say(w) }).join(" ") : ""
      color: Phos.inkDim
      font.pixelSize: Commons.Style.font.caption
    }
  }

  // Ads allowed for a while, then blocked again.
  Stop {
    visible: page.gate !== null && page.gate.show
    width: page.width
    hub: page.hub
    row: "gate"
    live: false
    Item {
      width: parent.width
      height: Math.max(gateCap.implicitHeight, gateButtons.implicitHeight)
      Caps { id: gateCap; anchors.verticalCenter: parent.verticalCenter; text: page.t("wd.ticket.gate") }
      Txt {
        visible: page.gate !== null && page.gate.state === "notNeeded"
        x: Commons.Style.space(70)
        anchors.verticalCenter: parent.verticalCenter
        text: page.t("wd.gate.notNeeded")
        color: Phos.inkDim
      }
      Row {
        id: gateButtons
        x: Commons.Style.space(70)
        spacing: Commons.Style.spacing.md
        Txt {
          visible: page.gate !== null && page.gate.state === "open"
          anchors.verticalCenter: parent.verticalCenter
          text: page.gate ? page.t("wd.gate.left").arg(page.gate.text) : ""
          color: Phos.warn
        }
        Repeater {
          model: page.itemsOf("gate")
          StopButton {
            required property string modelData
            required property int index
            hub: page.hub
            row: "gate"
            item: index
            actionEnabled: !page.hub.wdBusy
            text: modelData === "shut" ? page.t("wd.gate.shutNow") : page.t("wd.gate.s" + modelData)
          }
        }
      }
    }
  }

  Rule { width: page.width }

  Row {
    x: Commons.Style.space(10)
    spacing: Commons.Style.spacing.lg
    Repeater {
      model: page.itemsOf("tactions")
      StopButton {
        required property string modelData
        required property int index
        hub: page.hub
        row: "tactions"
        item: index
        actionEnabled: !page.hub.wdBusy
        text: modelData === "forget" && page.hub.askedKey !== "" && page.hub.askedKey === Model.armKey("tactions", "forget", page.mac)
          ? page.t("wd.act.forgetQ") : page.t("wd.act." + modelData)
      }
    }
  }

  Txt {
    visible: page.hub.wdNote !== ""
    width: page.width
    wrapMode: Text.Wrap
    maximumLineCount: 2
    text: page.hub.wdNote
    color: Phos.fault
  }
}
