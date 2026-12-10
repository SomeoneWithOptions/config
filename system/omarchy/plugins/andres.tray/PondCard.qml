import QtQuick
import QtQuick.Effects

// Frosted Pond Float card: slate fill lit from above, hairline edge, inner top
// highlight and a layered slate-tinted shadow (one light source above). The
// fill stays translucent so the Hyprland layer blur shows the wallpaper
// through it; shadow alpha stays under the blur rule's ignore_alpha cut.
//
// Kept identical in andres.menu, andres.notifications, andres.tray and the
// generated framed panels.
Item {
  id: card

  property real radius: 20
  property bool shadowed: true
  // 0 keeps the frosted fill; 1 makes it opaque. Raised where text has to
  // read over any wallpaper (notification cards).
  property real solidity: 0

  function solid(a) { return a + (1 - a) * Math.max(0, Math.min(1, solidity)) }

  // Pond Float tokens (see apps/t3code/themes/pond-float.json).
  readonly property color sheen: Qt.rgba(0.157, 0.180, 0.227, solid(0.82))
  readonly property color fill: Qt.rgba(0.106, 0.125, 0.157, solid(0.76))
  readonly property color base: Qt.rgba(0.094, 0.110, 0.141, solid(0.78))
  readonly property color edge: Qt.rgba(0.80, 0.84, 0.90, 0.10)
  readonly property color highlight: Qt.rgba(0.91, 0.93, 0.98, 0.07)

  // Wide, soft ambient shadow.
  RectangularShadow {
    visible: card.shadowed
    anchors.fill: parent
    offset: Qt.vector2d(6, 18)
    radius: card.radius
    blur: 44
    spread: -6
    color: Qt.rgba(0.012, 0.016, 0.024, 0.42)
  }

  // Tight contact shadow.
  RectangularShadow {
    visible: card.shadowed
    anchors.fill: parent
    offset: Qt.vector2d(1, 2)
    radius: card.radius
    blur: 6
    spread: 0
    color: Qt.rgba(0.012, 0.016, 0.024, 0.40)
  }

  Rectangle {
    anchors.fill: parent
    radius: card.radius
    antialiasing: true
    border.width: 1
    border.color: card.edge
    gradient: Gradient {
      GradientStop { position: 0.0; color: card.sheen }
      GradientStop { position: 0.45; color: card.fill }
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
