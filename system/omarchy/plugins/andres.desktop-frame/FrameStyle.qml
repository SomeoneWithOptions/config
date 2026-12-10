import QtQuick
import qs.Commons

// Shared geometry for the top strip and every Quickshell edge drawer.
QtObject {
    // Distance from screen edge — mirrors Hyprland general:gaps_out so
    // drawers line up with tiled windows.  Keep in sync with FramePanel.
    readonly property int edgeInset: Style.gapsOut > 0 ? Style.gapsOut * 2 : 10
    // Nook radius at the four desktop corners — follows Hyprland
    // decoration:rounding via Style.cornerRadius so frame curves like
    // windows inside it. Set to 0 to drop the corner decorations.
    readonly property int screenCornerRadius: Style.cornerRadius > 0 ? Style.cornerRadius : 18
    readonly property int topBarHeight: 42
    readonly property color frameColor: "#000000"
    // Window gap on the bar's side under a clear bar. The pills sit centred in
    // the bar, so 0 leaves the same space under them as above them. Drawers
    // floating under a clear bar use the same value (Menu, notifications,
    // FramePanel); keep them in step.
    readonly property int clearBarGap: 0
}
