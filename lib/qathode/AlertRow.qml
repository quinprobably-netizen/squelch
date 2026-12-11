import QtQuick
import qs.Commons as Commons

// One attention row in the glance: a mark by level, a sentence of up to two
// lines (never cut mid-fact), and on the last row "+N more".
//   level  "fault" (▲ red) | "warn" (▲ yellow) | "note" (· dim)
// A click emits clicked() (open what the alert is about).
Item {
  id: root

  property string level: "warn"
  property string text: ""
  property int more: 0
  // "%1" is the count.
  property string moreText: "+%1 more"

  signal clicked()

  readonly property alias markItem: mark
  readonly property alias textItem: sentence
  readonly property alias moreItem: moreLabel

  implicitWidth: mark.implicitWidth + sentence.implicitWidth + Commons.Style.spacing.md
  implicitHeight: Math.max(mark.implicitHeight, sentence.implicitHeight)

  Mark {
    id: mark
    tone: root.level === "fault" ? "fault" : (root.level === "warn" ? "warn" : "note")
  }

  Txt {
    id: sentence
    anchors.left: mark.right
    anchors.leftMargin: Commons.Style.spacing.md
    anchors.right: moreLabel.left
    wrapMode: Text.Wrap
    maximumLineCount: 2
    text: root.text
    color: root.level === "fault" ? Phos.fault : (root.level === "warn" ? Phos.warn : Phos.inkDim)
  }

  Txt {
    id: moreLabel
    anchors.right: parent.right
    visible: root.more > 0
    width: visible ? implicitWidth + Commons.Style.spacing.md : 0
    horizontalAlignment: Text.AlignRight
    text: root.moreText.arg(root.more)
    color: Phos.inkDim
  }

  MouseArea {
    anchors.fill: parent
    cursorShape: Qt.PointingHandCursor
    onClicked: root.clicked()
  }
}
