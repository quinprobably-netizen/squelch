pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons as Commons
import "../lib/qathode"
import "../components"
import "../Model.js" as Model

// One alert of the watchdog: what it is, who it is about, why it matters, in
// sentences; Dismiss (which clears it on the Pi's screen too), Mark known for
// a new device, and Open device. ‹ or Esc goes back to the list.
Column {
  id: page

  required property var hub
  readonly property var view: hub.view
  readonly property var call: hub.wdTicket !== null && hub.wdTicket.kind === "alert" ? Model.callOf(view, hub.wdTicket.alertId) : null
  readonly property var target: Model.alertOpenTarget(view, call)

  spacing: Commons.Style.spacing.sm

  function t(key) { return hub.t(key) }

  DetailHeader {
    width: page.width
    title: page.call ? page.hub.say(Model.callTitle(page.call)) : ""
    tone: page.call === null ? "" : (page.call.severity === "high" ? "fault" : (page.call.severity === "warn" ? "warn" : "note"))
    subtitle: page.call ? Model.callMeta(page.call, page.hub.timeFmt).map(function(w) { return page.hub.say(w) }).join(" · ") : ""
    onBack: page.hub.wdSetTicket(null)
  }

  Rule { width: page.width }

  GlowText {
    width: page.width
    wrapMode: Text.Wrap
    maximumLineCount: 3
    elide: Text.ElideRight
    text: page.call ? page.hub.say(Model.callSubject(page.view, page.call)) : ""
    color: Phos.phosphor
  }

  Txt {
    width: page.width
    wrapMode: Text.Wrap
    maximumLineCount: 3
    text: page.call ? page.hub.say(Model.callWho(page.view, page.call)) : ""
    color: Phos.inkDim
  }

  Repeater {
    model: page.call ? Model.callWhy(page.view, page.call, page.hub.timeFmt) : []
    Txt {
      required property var modelData
      width: page.width
      wrapMode: Text.Wrap
      maximumLineCount: 4
      text: page.hub.say(modelData)
    }
  }

  Txt {
    width: page.width
    wrapMode: Text.Wrap
    maximumLineCount: 2
    text: page.t("wd.alert.sync")
    color: Phos.inkDim
    font.pixelSize: Commons.Style.font.caption
  }

  Rule { width: page.width }

  Row {
    x: Commons.Style.space(10)
    spacing: Commons.Style.spacing.lg
    Repeater {
      model: {
        var i = Model.rowIndex(page.hub.rows, "tactions")
        return i < 0 ? [] : page.hub.rows[i].items
      }
      StopButton {
        required property string modelData
        required property int index
        hub: page.hub
        row: "tactions"
        item: index
        actionEnabled: !page.hub.wdBusy
        text: modelData === "open" ? (page.target ? page.hub.say(page.target.label) : "") : page.t("wd.act." + modelData)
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
