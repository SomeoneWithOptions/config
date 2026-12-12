import QtQuick

// One Pond pill: soft slate-tinted drop shadow, a fill lit from above, and a
// hairline edge. Kept identical in andres.pill and andres.workspaces.
Item {
  id: surface

  required property QtObject pond
  property color fill: pond.fill
  property color sheen: pond.sheen
  property color edge: pond.edge
  property real radius: Math.min(width, height) / 2
  property real hairline: 1
  property bool shadowed: true

  Rectangle {
    // One device pixel below the edge, with no side spread.
    visible: surface.shadowed
    opacity: 0.36
    anchors.fill: parent
    anchors.topMargin: surface.hairline
    anchors.bottomMargin: -surface.hairline
    radius: surface.radius
    color: surface.pond.shadow
    antialiasing: true
  }

  Rectangle {
    anchors.fill: parent
    radius: surface.radius
    antialiasing: true
    border.width: surface.hairline
    border.color: surface.edge
    gradient: Gradient {
      GradientStop {
        position: 0.0
        color: surface.sheen
        Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
      }
      GradientStop {
        position: 0.55
        color: surface.fill
        Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
      }
    }

    Behavior on border.color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
  }
}
