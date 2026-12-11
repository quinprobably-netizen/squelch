pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons as Commons
import "../lib/qathode"
import "../components"
import "../Model.js" as Model

// WATCHDOG: what the qberrypi beside the Pi-hole has seen. The alerts
// waiting (newest first; Dismiss all asks twice), every device on the network
// in the order held for this opening, the default for devices (to "ads
// allowed" asks first), and the Pi's screen lock. Enter on an alert or a
// device opens its page.
Column {
  id: page

  required property var hub
  readonly property var view: hub.view
  readonly property var wd: view.watchdog
  readonly property var head: Model.boardHead(view)

  spacing: Commons.Style.spacing.sm

  // Rows that are not cursor stops line up with the ones that are.
  readonly property int inset: Commons.Style.space(10)

  function t(key) { return hub.t(key) }
  function sevTone(sev) { return sev === "high" ? "fault" : (sev === "warn" ? "warn" : "note") }
  function asked(row, item) { return hub.askedKey !== "" && hub.askedKey === Model.armKey(row, item, "") }

  // ------------------------------------------------------------- alerts
  Item {
    visible: page.wd.bay.calls.length > 0
    width: page.width
    height: visible ? dismissAll.implicitHeight : 0
    Caps {
      anchors.verticalCenter: parent.verticalCenter
      text: page.t("wd.queue.head")
    }
    Stop {
      id: dismissAll
      anchors.right: parent.right
      width: Math.min(page.width / 2 + Commons.Style.space(40), implicitWidth)
      hub: page.hub
      row: "queue"
      StopButton {
        hub: page.hub
        row: "queue"
        text: page.asked("queue", "dismissall") ? page.t("wd.queue.dismissAllQ") : page.t("wd.queue.dismissAll")
      }
    }
  }

  Repeater {
    model: page.wd.bay.calls
    Stop {
      id: callRow
      required property var modelData
      readonly property var call: modelData
      readonly property var brief: Model.callBrief(page.view, call)
      width: page.width
      hub: page.hub
      row: "call:" + call.id

      Row {
        spacing: Commons.Style.spacing.md
        Mark { tone: page.sevTone(callRow.call.severity) }
        Txt {
          text: page.hub.say(Model.callTitle(callRow.call))
          color: callRow.call.severity === "high" ? Phos.fault : (callRow.call.severity === "warn" ? Phos.warn : Phos.ink)
        }
        Txt {
          text: page.hub.say(Model.callJackName(page.view, callRow.call))
        }
      }
      Txt {
        visible: callRow.brief !== null
        width: parent.width
        leftPadding: Commons.Style.space(16)
        text: callRow.brief ? page.hub.say(callRow.brief) : ""
        color: Phos.inkDim
      }
    }
  }

  Txt {
    visible: page.wd.bay.calls.length === 0
    leftPadding: page.inset
    width: page.width
    text: page.hub.say(Model.quietLine(page.view, page.hub.timeFmt))
    color: Phos.inkDim
  }

  Rule { width: page.width }

  // ------------------------------------------------------------ devices
  Caps {
    width: page.width
    text: page.hub.strings.tn("wd.devices", page.head.devices).arg(page.head.devices)
      + (page.head.offline > 0 ? " · " + page.t("wd.offlineCount").arg(page.head.offline) : "")
  }

  Repeater {
    // The devices themselves, in the held order: a row never looks up a
    // device that the state has just taken away.
    model: page.hub.wdOrder.map(function(mac) { return Model.jackOf(page.view, mac) }).filter(function(j) { return j !== null })
    Stop {
      id: devRow
      required property var modelData
      readonly property var readout: Model.jackReadout(modelData, page.hub.nowS)
      width: page.width
      hub: page.hub
      row: "dev:" + modelData.mac

      Item {
        width: parent.width
        height: devName.implicitHeight
        Row {
          spacing: Commons.Style.spacing.md
          Mark { tone: devRow.readout.offline ? "off" : (devRow.readout.isNew ? "warn" : "ok") }
          Txt {
            id: devName
            width: Math.min(implicitWidth, page.width - Commons.Style.space(200))
            text: devRow.readout.name !== "" ? devRow.readout.name : devRow.readout.tail
            color: devRow.readout.offline ? Phos.inkDim : Phos.ink
          }
          Txt {
            visible: devRow.readout.isNew
            text: page.t("wd.new")
            color: Phos.warn
            font.pixelSize: Commons.Style.font.caption
            anchors.verticalCenter: devName.verticalCenter
          }
        }
        Txt {
          anchors.right: parent.right
          width: Math.min(implicitWidth, Commons.Style.space(160))
          horizontalAlignment: Text.AlignRight
          text: page.hub.say(devRow.readout.how)
          color: Phos.inkDim
        }
      }
    }
  }

  Rule { width: page.width }

  // ---------------------------------------------- the default, the lock
  Stop {
    width: page.width
    hub: page.hub
    row: "normal"
    Kv {
      width: parent.width
      label: page.t("wd.default")
      value: page.t(page.wd.exemptDefault ? "wd.rail.pass" : "wd.rail.blocked")
      valueColor: page.wd.exemptDefault ? Phos.warn : Phos.ok
    }
  }

  Column {
    visible: page.hub.wdFlip
    width: page.width
    spacing: Commons.Style.spacing.xs
    Txt {
      width: page.width
      leftPadding: page.inset
      wrapMode: Text.Wrap
      maximumLineCount: 3
      text: page.hub.strings.tn("wd.flipQ", page.wd.bay.flipCount).arg(page.wd.bay.flipCount)
      color: Phos.warn
    }
    Row {
      x: page.inset
      spacing: Commons.Style.spacing.lg
      StopButton { hub: page.hub; row: "flip"; item: 0; text: page.t("wd.flipYes") }
      StopButton { hub: page.hub; row: "flip"; item: 1; text: page.t("wd.flipNo") }
    }
  }

  Stop {
    id: pinRow
    readonly property var items: {
      var i = Model.rowIndex(page.hub.rows, "pin")
      return i < 0 ? [] : page.hub.rows[i].items
    }
    width: page.width
    hub: page.hub
    row: "pin"

    Item {
      width: parent.width
      height: pinButtons.implicitHeight
      Txt {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width - pinButtons.width - Commons.Style.spacing.lg
        text: page.t("wd.pin.label") + " · " + (page.wd.pinSet ? page.t("wd.pin.isSet") : page.t("wd.pin.none"))
        color: Phos.inkDim
      }
      Row {
        id: pinButtons
        anchors.right: parent.right
        spacing: Commons.Style.spacing.md
        Repeater {
          model: pinRow.items
          StopButton {
            required property string modelData
            required property int index
            hub: page.hub
            row: "pin"
            item: index
            text: modelData === "clear" && page.asked("pin", "clear") ? page.t("wd.pin.clearQ") : page.t("wd.pin." + modelData)
          }
        }
      }
    }

    // The PIN, typed in place: four digits, sent on the runner's stdin and
    // kept nowhere.
    Column {
      visible: page.hub.wdPinOpen
      width: parent.width
      spacing: Commons.Style.spacing.xs
      Field {
        id: pin
        objectName: "squelchPin"
        width: Commons.Style.space(90)
        password: true
        maximumLength: 4
        placeholder: page.t("wd.pin.placeholder")
        validator: RegularExpressionValidator { regularExpression: /[0-9]{0,4}/ }
        inputMethodHints: Qt.ImhDigitsOnly
        onAccepted: page.hub.wdSubmitPin(pin)
        onEscaped: page.hub.wdClosePin()
        onEditingChanged: page.hub.wdFieldFocus("pin", editing)
        onVisibleChanged: {
          pin.text = ""
          if (visible) Qt.callLater(function() { if (pin.visible) pin.takeKeys() })
        }
        Component.onDestruction: pin.text = ""
      }
      Txt {
        text: page.hub.wdPinNote !== "" ? page.hub.wdPinNote : page.t("wd.pin.hint")
        color: page.hub.wdPinNote !== "" ? Phos.fault : Phos.inkDim
      }
      Connections {
        target: page.hub
        function onWdPinSubmitRequested() { if (page.hub.wdPinOpen) page.hub.wdSubmitPin(pin) }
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
