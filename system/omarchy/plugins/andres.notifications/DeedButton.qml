// One thing a notification can do: a Pond pill under the card's text. The
// first one is the primary, tinted lilac; the rest are frosted. Filled a shade
// brighter on hover.

import QtQuick
import qs.Commons
import qs.Commons as Commons

Item {
  id: button

  property var deed: ({})
  // Not "card": the toast's id is `card`, so a property of that name would
  // bind to itself and stay null.
  property var toast: null
  property string hint: ""              // the number key, in keyboard mode
  property bool primary: false
  property real maxWidth: Style.space(320)

  readonly property color textColor: "#e7ebf1"
  readonly property color lilac: "#c4a7f7"
  readonly property real padX: Style.space(14)

  // Matched on the value: a card with two codes has two Copy buttons.
  readonly property bool taken: toast && deed.kind === "code" && toast.copiedCode === String(deed.value)

  // The deck's hover region sits above every card, so hover is worked out
  // from the pointer position the deck hands down.
  readonly property bool hot: toast ? toast.pointerOver(button) : false

  // A tick rather than a past-tense verb, so the width does not change.
  readonly property string labelText: taken ? "\u{f012c}" : String(deed.label || "")

  readonly property real hintWidth: hintText.visible ? hintText.implicitWidth + content.spacing : 0
  width: Math.min(maxWidth, Math.ceil(labelMetrics.advanceWidth) + hintWidth + padX * 2)
  height: Style.space(28)

  Rectangle {
    anchors.fill: parent
    radius: height / 2
    antialiasing: true
    color: button.primary
           ? Qt.rgba(0.769, 0.655, 0.969, button.hot ? 0.26 : 0.16)
           : Qt.rgba(0.906, 0.922, 0.945, button.hot ? 0.13 : 0.07)
    border.width: 1
    border.color: button.primary ? Qt.rgba(0.769, 0.655, 0.969, 0.22) : Qt.rgba(0.80, 0.84, 0.90, 0.09)
    Behavior on color { ColorAnimation { duration: Style.duration(120) } }
  }

  Row {
    id: content
    anchors.centerIn: parent
    spacing: Style.space(6)

    Text {
      id: hintText
      visible: button.hint !== ""
      text: button.hint
      textFormat: Text.PlainText
      color: button.lilac
      font.family: label.font.family
      font.pixelSize: Style.font.caption
      font.bold: true
      anchors.verticalCenter: parent.verticalCenter
    }

    Text {
      id: label
      // Cut short only when it cannot fit: measured apart from the label, as
      // an elided label's own width can come out a hair short of the text.
      readonly property real room: button.width - button.padX * 2 - button.hintWidth
      readonly property bool tooLong: labelMetrics.advanceWidth > room
      // Never its own implicit width, which would bind the width to itself.
      width: tooLong ? room : Math.ceil(labelMetrics.advanceWidth)
      text: button.labelText
      textFormat: Text.PlainText
      elide: tooLong ? Text.ElideRight : Text.ElideNone
      color: button.primary ? button.lilac
                            : (button.hot ? button.textColor : Qt.rgba(0.906, 0.922, 0.945, 0.85))
      // The copied tick is an icon-font glyph; labels are DM Sans like the card.
      font.family: button.taken ? Style.font.family : "DM Sans"
      font.pixelSize: Style.font.body
      font.weight: Font.Medium
      anchors.verticalCenter: parent.verticalCenter
    }
  }

  TextMetrics { id: labelMetrics; font: label.font; text: button.labelText }

  MouseArea {
    anchors.fill: parent
    cursorShape: Qt.PointingHandCursor
    onClicked: button.toast.doDeed(button.deed)
  }
}
