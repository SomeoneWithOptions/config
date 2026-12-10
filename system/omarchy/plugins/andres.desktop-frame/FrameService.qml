pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

Item {
    id: root

    property var shell
    property bool enabled: true

    FrameStyle { id: style }

    readonly property var bar: shell && shell.bar ? shell.bar : null
    // Bar edge: top, bottom, left or right. The frame follows it.
    readonly property string position: bar && bar.position ? String(bar.position) : "top"
    readonly property bool vertical: position === "left" || position === "right"
    // Standalone uses Waybar height; Quattro tracks shell bar thickness, which
    // is already the vertical size when the bar sits on a side.
    readonly property int barThickness: bar && bar.barSize ? bar.barSize : style.topBarHeight
    readonly property color frameColor: style.frameColor
    readonly property int cornerRadius: style.screenCornerRadius
    // Omarchy 4.0.6 hands third-party plugins a scalar bar-state facade with no
    // `transparent`; the public bar config carries the same shell.json flag.
    readonly property bool barTransparent: bar && bar.transparent !== undefined
        ? bar.transparent === true
        : root.configTransparent(shell && shell.barConfig ? shell.barConfig : null)

    // Same rule as Bar.qml: `background` is opaque, glassy or none; a config
    // from before it says `transparent`, and saying neither means clear.
    function configTransparent(config) {
        if (!config) return false
        if (config.background) return config.background === "none"
        return config.transparent !== false
    }
    readonly property bool barHidden: bar ? bar.barHidden === true : false
    // An opaque bar gets a black strip under it and the frame curves out of
    // the strip. A clear bar has no strip: all four nooks sit on the screen
    // edges, so the desktop keeps rounded corners on every side.
    readonly property bool stripShown: !barTransparent && !barHidden

    // Window gaps follow the bar. Hyprland's gaps_out (looknfeel.lua) holds
    // every side; the bar's side shrinks under a clear bar so windows sit as
    // close under the pills as the pills sit to the screen edge. Set through a
    // workspace rule, not general:gaps_out, which the shell reads (its first
    // value) as the popup margin for everything.
    readonly property int windowGap: style.edgeInset
    function sideGap(edge) {
        if (root.barHidden || root.position !== edge) return root.windowGap
        return root.stripShown ? root.windowGap : style.clearBarGap
    }
    readonly property string gapRule: "hl.workspace_rule({ workspace = \"s[false]\", gaps_out = { top = "
        + sideGap("top") + ", right = " + sideGap("right") + ", bottom = " + sideGap("bottom")
        + ", left = " + sideGap("left") + " } })"
    property bool gapPending: false

    function applyGaps() {
        if (!root.enabled) return
        if (gapProc.running) {
            root.gapPending = true
            return
        }
        gapProc.command = ["hyprctl", "eval", root.gapRule]
        gapProc.running = true
    }

    onGapRuleChanged: applyGaps()
    onEnabledChanged: applyGaps()
    Component.onCompleted: applyGaps()

    Process {
        id: gapProc
        onExited: {
            if (!root.gapPending) return
            root.gapPending = false
            Qt.callLater(root.applyGaps)
        }
    }

    // A config reload drops runtime workspace rules.
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event && String(event.name) === "configreloaded") root.applyGaps()
        }
    }

    function inset(edge) {
        return root.stripShown && root.position === edge ? root.barThickness - 1 : 0
    }

    // The strip sits on Bottom: the bar is already a Top layer covering the
    // same pixels, and racing it would hide the bar.
    Variants {
        model: root.enabled ? Quickshell.screens : []

        PanelWindow {
            required property var modelData
            readonly property var hyprMonitor: Hyprland.monitorFor(modelData)
            readonly property bool fullscreen: hyprMonitor && hyprMonitor.activeWorkspace
                ? hyprMonitor.activeWorkspace.hasFullscreen : false

            screen: modelData
            visible: root.enabled && root.stripShown && !fullscreen
            color: root.frameColor
            surfaceFormat.opaque: false
            mask: Region {}
            anchors {
                top: root.position !== "bottom"
                bottom: root.position !== "top"
                left: root.position !== "right"
                right: root.position !== "left"
            }
            implicitHeight: root.vertical ? 0 : root.barThickness
            implicitWidth: root.vertical ? root.barThickness : 0
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "andres-desktop-frame-top"
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        }
    }

    // Black nooks at the four desktop corners. On the bar's edge they hang
    // from the strip (1px tuck, so no seam on fractional scale); everywhere
    // else they sit on the screen edge. Only the gap is painted, so windows
    // keep their own rounding and the frame reads as one continuous curve.
    Variants {
        model: root.enabled && style.screenCornerRadius > 0 ? Quickshell.screens : []

        PanelWindow {
            id: cornerPanel
            required property var modelData
            readonly property var hyprMonitor: Hyprland.monitorFor(modelData)
            readonly property bool fullscreen: hyprMonitor && hyprMonitor.activeWorkspace
                ? hyprMonitor.activeWorkspace.hasFullscreen : false
            readonly property int corner: root.cornerRadius

            screen: modelData
            visible: root.enabled && !fullscreen
            color: "transparent"
            surfaceFormat.opaque: false
            mask: Region {}
            anchors { top: true; right: true; bottom: true; left: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "andres-desktop-frame-corners"
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            // Top-left, top-right, bottom-right, bottom-left.
            Fillet { x: root.inset("left"); y: root.inset("top"); rotation: 270 }
            Fillet {
                x: cornerPanel.width - cornerPanel.corner - root.inset("right")
                y: root.inset("top")
                rotation: 0
            }
            Fillet {
                x: cornerPanel.width - cornerPanel.corner - root.inset("right")
                y: cornerPanel.height - cornerPanel.corner - root.inset("bottom")
                rotation: 90
            }
            Fillet {
                x: root.inset("left")
                y: cornerPanel.height - cornerPanel.corner - root.inset("bottom")
                rotation: 180
            }
        }
    }

    component Fillet: FrameJoin {
        cornerRadius: root.cornerRadius
        frameColor: root.frameColor
    }
}
