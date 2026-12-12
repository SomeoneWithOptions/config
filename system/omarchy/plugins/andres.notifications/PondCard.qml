import QtQuick

// Pond Glass card: a thin, translucent slate pane the Hyprland layer blur
// frosts, a faint wash lit from above, a light hairline edge and an inner top
// highlight. No drop shadow or halo: the edge and the blur alone separate the
// card from what is behind it. Fill alpha stays above the blur rule's
// ignore_alpha cut (windows.lua), so the whole card is frosted.
//
// Kept identical in andres.menu, andres.notifications, andres.tray and the
// generated framed panels.
Item {
  id: card

  property real radius: 20
  // 0 keeps the glass; 1 makes it opaque. Raised where text has to read over
  // any wallpaper (notification cards).
  property real solidity: 0

  function solid(a) { return a + (1 - a) * Math.max(0, Math.min(1, solidity)) }

  // Pond Float slate (see apps/t3code/themes/pond-float.json), thinned to glass.
  readonly property color sheen: Qt.rgba(0.188, 0.208, 0.251, solid(0.50))
  readonly property color fill: Qt.rgba(0.122, 0.137, 0.169, solid(0.52))
  readonly property color base: Qt.rgba(0.098, 0.110, 0.137, solid(0.56))
  readonly property color edge: Qt.rgba(0.90, 0.92, 0.96, 0.13)
  readonly property color highlight: Qt.rgba(0.95, 0.96, 1.0, 0.10)

  Rectangle {
    anchors.fill: parent
    radius: card.radius
    antialiasing: true
    border.width: 1
    border.color: card.edge
    gradient: Gradient {
      GradientStop { position: 0.0; color: card.sheen }
      GradientStop { position: 0.4; color: card.fill }
      GradientStop { position: 1.0; color: card.base }
    }
  }

  // Inner top edge catching the light.
  Rectangle {
    anchors.top: parent.top
    anchors.topMargin: 1
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.leftMargin: card.radius * 0.6
    anchors.rightMargin: card.radius * 0.6
    height: 1
    color: card.highlight
  }
}
