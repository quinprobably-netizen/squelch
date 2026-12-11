import QtQuick
import qs.Commons as Commons

// The head of a detail page: ‹ (click or Esc goes back), the item's mark,
// its title in phosphor, a dim subtitle, and a dim trailing note at the
// right edge.
//   DetailHeader { title: "ryzen"; tone: "down"; subtitle: "pool"; trailing: "milfbox"
//                  onBack: root.closeHost() }
// tone "" hides the mark.
Item {
  id: root

  property string title: ""
  property string tone: ""
  property string subtitle: ""
  property string trailing: ""

  signal back()

  readonly property alias backItem: backArrow
  readonly property alias markItem: mark
  readonly property alias titleItem: titleText
  readonly property alias subtitleItem: sub
  readonly property alias trailingItem: trail

  implicitWidth: titleText.x + titleText.implicitWidth + Commons.Style.spacing.lg + sub.implicitWidth
    + Commons.Style.spacing.lg + trail.implicitWidth
  implicitHeight: titleText.implicitHeight

  Txt {
    id: backArrow
    text: "‹"
    color: Phos.phosphor
    MouseArea {
      anchors.fill: parent
      anchors.margins: -Commons.Style.spacing.sm
      cursorShape: Qt.PointingHandCursor
      onClicked: root.back()
    }
  }
  Mark {
    id: mark
    visible: root.tone.length > 0
    x: Commons.Style.space(14)
    tone: root.tone.length > 0 ? root.tone : "off"
  }
  Txt {
    id: titleText
    x: mark.visible ? Commons.Style.space(30) : Commons.Style.space(14)
    text: root.title
    color: Phos.phosphor
  }
  Txt {
    id: sub
    anchors.left: titleText.right
    anchors.leftMargin: Commons.Style.spacing.lg
    anchors.right: trail.left
    anchors.rightMargin: Commons.Style.spacing.lg
    text: root.subtitle
    color: Phos.inkDim
  }
  Txt {
    id: trail
    anchors.right: parent.right
    text: root.trailing
    color: Phos.inkDim
  }
}
