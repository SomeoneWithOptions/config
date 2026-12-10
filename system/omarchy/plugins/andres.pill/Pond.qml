import QtQuick

// Pond Float palette for bar pills (same tokens as the T3 Code Pond Float
// theme: slate panels, lilac accent, edge lit from above, slate-tinted shadow).
//
// A clear bar picks its text color against the wallpaper, so dark text means
// a light wallpaper. The pill then turns light too, keeping its own label
// readable and sitting in the wallpaper's tone instead of punching a hole in
// it. Light text (dark wallpaper, opaque bar, mist) keeps the slate pill.
//
// Kept identical in andres.pill and andres.workspaces.
QtObject {
  property color foreground: "#e7ebf1"

  readonly property real luminance: 0.2126 * foreground.r + 0.7152 * foreground.g + 0.0722 * foreground.b
  readonly property bool light: luminance < 0.5

  readonly property color fill: light ? Qt.rgba(0.941, 0.949, 0.969, 0.72) : Qt.rgba(0.106, 0.125, 0.157, 0.74)
  readonly property color fillHover: light ? Qt.rgba(1, 1, 1, 0.90) : Qt.rgba(0.149, 0.176, 0.220, 0.92)
  // Top of the vertical gradient: the light source sits above.
  readonly property color sheen: light ? Qt.rgba(1, 1, 1, 0.86) : Qt.rgba(0.149, 0.173, 0.216, 0.80)
  readonly property color edge: light ? Qt.rgba(0.055, 0.067, 0.086, 0.10) : Qt.rgba(0.80, 0.84, 0.90, 0.10)
  readonly property color shadow: light ? Qt.rgba(0.055, 0.067, 0.086, 0.14) : Qt.rgba(0.012, 0.016, 0.024, 0.42)
  readonly property color accent: light ? "#7a5cc2" : "#c4a7f7"
  readonly property color accentHover: light ? "#8a6dd0" : "#d3bcfa"
  readonly property color accentEdge: light ? Qt.rgba(0.35, 0.24, 0.62, 0.40) : Qt.rgba(0.86, 0.80, 0.98, 0.55)
  readonly property color accentText: light ? "#ffffff" : "#1a1426"
  readonly property color urgent: light ? "#b5536f" : "#e5a2b5"
}
