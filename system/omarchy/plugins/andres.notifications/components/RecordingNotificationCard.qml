// Rich Loom recording notification card. Pure presentational component.
// Matches Toast.qml's Pond Float surface: frosted PondCard slate, DM Sans,
// circular icon disc, circular hover-close button, and pill actions.

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import qs.Commons
import ".."

Item {
  id: root

  property string summary: ""
  property string image: ""
  property color accent: "#c4a7f7"
  property real cornerRadius: Style.space(20)

  readonly property bool hovered: hoverTracker.hovered

  signal playRequested()
  signal uploadRequested()
  signal deleteRequested()
  signal closeRequested()

  readonly property string resolvedPreviewSource: imageSource(image)

  // Pond Float tokens, matching Toast.qml and DeedButton.qml.
  readonly property color textColor: "#e7ebf1"
  readonly property color secondaryColor: Qt.rgba(0.906, 0.922, 0.945, 0.85)
  readonly property color edgeColor: Qt.rgba(0.80, 0.84, 0.90, 0.09)
  readonly property color rose: "#e5a2b5"
  readonly property real hairline: 1
  readonly property real radius: cornerRadius > 0 ? cornerRadius : Style.space(20)
  readonly property real mediaRadius: Style.space(12)
  readonly property int actionSpacing: Style.space(8)
  // Delete sits beside Upload when both fit at natural width; else it wraps
  // onto its own row.
  readonly property bool actionsInline: uploadRow.implicitWidth + deleteRow.implicitWidth
    + 4 * Style.space(12) + actionSpacing <= actions.width

  function imageSource(src) {
    var value = String(src || "")
    if (value.length === 0) return ""
    if (value.indexOf("file://") === 0 || value.indexOf("image://") === 0) return value
    if (value.charAt(0) === "/") return Util.fileUrl(value)
    return Quickshell.iconPath(value, true)
  }

  implicitWidth: Style.space(360)
  implicitHeight: mainColumn.implicitHeight + hairline * 2

  HoverHandler { id: hoverTracker }

  // Same compact drop shadow as Toast.qml so stacked cards stay under the blur
  // rule's ignore_alpha cut.
  RectangularShadow {
    anchors.fill: plate
    offset: Qt.vector2d(0, Style.space(6))
    radius: root.radius
    blur: Style.space(20)
    spread: -Style.space(4)
    color: Qt.rgba(0.012, 0.016, 0.024, 0.38)
  }
  RectangularShadow {
    anchors.fill: plate
    offset: Qt.vector2d(0, 1.5)
    radius: root.radius
    blur: 3
    color: Qt.rgba(0.012, 0.016, 0.024, 0.40)
  }

  PondCard {
    id: plate
    anchors.fill: parent
    radius: root.radius
    shadowed: false
    solidity: 0.58   // as Toast.qml's cardSolidity: text reads over any wallpaper
  }

  Rectangle {
    anchors.fill: plate
    anchors.margins: root.hairline
    radius: root.radius - root.hairline
    visible: root.hovered
    color: Qt.rgba(1, 1, 1, 0.035)
  }

  // Root background right-click dismiss
  MouseArea {
    anchors.fill: parent
    acceptedButtons: Qt.RightButton
    onClicked: function(mouse) {
      if (mouse.button === Qt.RightButton) {
        root.closeRequested()
      }
    }
  }

  ColumnLayout {
    id: mainColumn
    anchors.top: parent.top
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.topMargin: root.hairline
    anchors.leftMargin: root.hairline
    anchors.rightMargin: root.hairline
    spacing: 0

    // Header: frosted icon disc + app name + circular hover close.
    RowLayout {
      id: headerRow
      Layout.fillWidth: true
      Layout.leftMargin: Style.space(14)
      Layout.rightMargin: Style.space(14)
      Layout.topMargin: Style.space(12)
      spacing: Style.space(8)

      Rectangle {
        Layout.preferredWidth: Style.space(24)
        Layout.preferredHeight: Style.space(24)
        radius: width / 2
        antialiasing: true
        color: Qt.rgba(1, 1, 1, 0.07)
        border.width: root.hairline
        border.color: root.edgeColor

        Text {
          anchors.centerIn: parent
          text: "󰕧"
          textFormat: Text.PlainText
          color: root.textColor
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
          renderType: Text.QtRendering
        }
      }

      Text {
        Layout.fillWidth: true
        text: "Loom"
        textFormat: Text.PlainText
        color: root.secondaryColor
        font.family: "DM Sans"
        font.pixelSize: Style.font.bodySmall
        font.weight: Font.DemiBold
        font.letterSpacing: 0.2
        elide: Text.ElideRight
        renderType: Text.QtRendering
      }

      // Hover close affordance matching Toast.qml. Space always reserved —
      // opacity only, so hover never shifts layout.
      Item {
        id: closeButton
        Layout.preferredWidth: Style.space(20)
        Layout.preferredHeight: Style.space(20)
        opacity: root.hovered ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Style.duration(150); easing.type: Easing.InOutQuad } }

        Rectangle {
          anchors.fill: parent
          radius: width / 2
          antialiasing: true
          color: closeMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.07)
          Behavior on color { ColorAnimation { duration: Style.duration(120) } }
        }

        Text {
          anchors.centerIn: parent
          text: "×"
          textFormat: Text.PlainText
          color: closeMouse.containsMouse ? root.textColor : root.secondaryColor
          font.family: "DM Sans"
          font.pixelSize: Style.font.body
          renderType: Text.QtRendering
        }

        MouseArea {
          id: closeMouse
          anchors.fill: parent
          anchors.margins: -Style.space(4)
          hoverEnabled: true
          enabled: root.hovered
          cursorShape: Qt.PointingHandCursor
          acceptedButtons: Qt.LeftButton
          onClicked: root.closeRequested()
        }
      }
    }

    Text {
      id: title
      Layout.fillWidth: true
      Layout.leftMargin: Style.space(14)
      Layout.rightMargin: Style.space(14)
      Layout.topMargin: Style.space(6)
      text: root.summary.length > 0 ? root.summary : "Screen recording saved"
      textFormat: Text.PlainText
      color: root.textColor
      font.family: "DM Sans"
      font.pixelSize: Style.font.title
      font.weight: Font.DemiBold
      wrapMode: Text.WordWrap
      elide: Text.ElideRight
      maximumLineCount: 2
      lineHeight: 1.2
      renderType: Text.QtRendering
    }

    // Video preview: fixed 112px tall, aspect preserved without distortion
    Rectangle {
      id: preview
      Layout.fillWidth: true
      Layout.leftMargin: Style.space(14)
      Layout.rightMargin: Style.space(14)
      Layout.topMargin: Style.space(10)
      Layout.preferredHeight: Style.space(112)
      color: "#151a21"
      radius: root.mediaRadius
      border.width: root.hairline
      border.color: root.edgeColor
      clip: true

      // Intentional placeholder when image is missing or failed to load
      Rectangle {
        anchors.fill: parent
        color: "#151a21"
        radius: parent.radius
        visible: !root.resolvedPreviewSource || previewImage.status !== Image.Ready

        Text {
          anchors.centerIn: parent
          anchors.verticalCenterOffset: -Style.space(6)
          text: "󰕧"
          textFormat: Text.PlainText
          color: Util.alpha(root.textColor, 0.15)
          font.family: Style.font.family
          font.pixelSize: Style.font.displayLarge
          renderType: Text.QtRendering
        }
      }

      Image {
        id: previewImage
        anchors.fill: parent
        anchors.margins: 1
        source: root.resolvedPreviewSource
        sourceSize.width: Math.round(width * Screen.devicePixelRatio)
        sourceSize.height: Math.round(height * Screen.devicePixelRatio)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        smooth: true
        mipmap: true
        visible: status === Image.Ready
      }

      // Play button circle overlay
      Rectangle {
        width: Style.space(38)
        height: width
        radius: width / 2
        anchors.centerIn: parent
        color: Util.alpha("#0e1116", previewMouse.containsMouse ? 0.78 : 0.62)
        border.width: root.hairline
        border.color: Util.alpha("#e7ebf1", previewMouse.containsMouse ? 0.35 : 0.16)
        Behavior on color { ColorAnimation { duration: Style.duration(120) } }

        Text {
          anchors.centerIn: parent
          anchors.horizontalCenterOffset: Style.space(2)
          text: "󰐊"
          textFormat: Text.PlainText
          color: root.textColor
          font.family: Style.font.family
          font.pixelSize: Style.font.heading
          renderType: Text.QtRendering
        }
      }

      Text {
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.margins: Style.space(9)
        text: "Play local video"
        textFormat: Text.PlainText
        color: root.textColor
        font.family: "DM Sans"
        font.pixelSize: Style.font.caption
        font.weight: Font.Medium
        style: Text.Outline
        styleColor: Util.alpha("#0e1116", 0.85)
        renderType: Text.QtRendering
      }

      MouseArea {
        id: previewMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: function(mouse) {
          if (mouse.button === Qt.RightButton) {
            root.closeRequested()
          } else {
            root.playRequested()
          }
        }
      }
    }

    GridLayout {
      id: actions
      Layout.fillWidth: true
      Layout.leftMargin: Style.space(14)
      Layout.rightMargin: Style.space(14)
      Layout.topMargin: Style.space(10)
      Layout.bottomMargin: Style.space(14)
      columns: root.actionsInline ? 2 : 1
      columnSpacing: root.actionsInline ? root.actionSpacing : 0
      rowSpacing: root.actionSpacing

      // Primary Upload to Loom pill, matching DeedButton's tinted pill look.
      Rectangle {
        id: uploadAction
        Layout.fillWidth: true
        Layout.preferredHeight: Style.space(34)
        color: Util.alpha(root.accent, uploadMouse.containsMouse ? 0.26 : 0.16)
        radius: height / 2
        antialiasing: true
        border.width: root.hairline
        border.color: Util.alpha(root.accent, uploadMouse.containsMouse ? 0.36 : 0.22)
        Behavior on color { ColorAnimation { duration: Style.duration(120) } }

        RowLayout {
          id: uploadRow
          anchors.fill: parent
          anchors.leftMargin: Style.space(12)
          anchors.rightMargin: Style.space(12)
          spacing: Style.space(8)

          Text {
            text: "󰕒"
            textFormat: Text.PlainText
            color: root.accent
            font.family: Style.font.family
            font.pixelSize: Style.font.icon
            renderType: Text.QtRendering
            Layout.alignment: Qt.AlignVCenter
          }

          Text {
            text: "Upload to Loom"
            textFormat: Text.PlainText
            color: root.textColor
            font.family: "DM Sans"
            font.pixelSize: Style.font.body
            font.weight: Font.Medium
            renderType: Text.QtRendering
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            elide: Text.ElideRight
          }

          Text {
            text: "›"
            textFormat: Text.PlainText
            color: root.accent
            font.family: "DM Sans"
            font.pixelSize: Style.font.subtitle
            font.weight: Font.DemiBold
            renderType: Text.QtRendering
            Layout.alignment: Qt.AlignVCenter
          }
        }

        MouseArea {
          id: uploadMouse
          anchors.fill: parent
          hoverEnabled: true
          acceptedButtons: Qt.LeftButton | Qt.RightButton
          cursorShape: Qt.PointingHandCursor
          onClicked: function(mouse) {
            if (mouse.button === Qt.RightButton) {
              root.closeRequested()
            } else {
              root.uploadRequested()
            }
          }
        }
      }

      // Delete recording pill. Deletes on click, no confirmation.
      Rectangle {
        id: deleteAction
        Layout.fillWidth: !root.actionsInline
        Layout.preferredWidth: deleteRow.implicitWidth + 2 * Style.space(14)
        Layout.preferredHeight: Style.space(34)
        color: Util.alpha(root.rose, deleteMouse.containsMouse ? 0.24 : 0.12)
        radius: height / 2
        antialiasing: true
        border.width: root.hairline
        border.color: Util.alpha(root.rose, deleteMouse.containsMouse ? 0.36 : 0.22)
        Behavior on color { ColorAnimation { duration: Style.duration(120) } }

        RowLayout {
          id: deleteRow
          anchors.centerIn: parent
          spacing: Style.space(6)

          Text {
            text: "󰆴"
            textFormat: Text.PlainText
            color: root.rose
            font.family: Style.font.family
            font.pixelSize: Style.font.icon
            renderType: Text.QtRendering
            Layout.alignment: Qt.AlignVCenter
          }

          Text {
            text: "Delete"
            textFormat: Text.PlainText
            color: root.rose
            font.family: "DM Sans"
            font.pixelSize: Style.font.body
            font.weight: Font.Medium
            renderType: Text.QtRendering
            Layout.alignment: Qt.AlignVCenter
          }
        }

        MouseArea {
          id: deleteMouse
          anchors.fill: parent
          hoverEnabled: true
          acceptedButtons: Qt.LeftButton | Qt.RightButton
          cursorShape: Qt.PointingHandCursor
          onClicked: function(mouse) {
            if (mouse.button === Qt.RightButton) {
              root.closeRequested()
            } else {
              root.deleteRequested()
            }
          }
        }
      }
    }
  }
}
