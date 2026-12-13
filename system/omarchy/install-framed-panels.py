#!/usr/bin/env python3
"""Generate user-owned Quattro panel clones attached to top desktop frame.

Panels hang from the frame strip under an opaque top bar and float as rounded
cards under a clear bar or a bar on any other edge."""

import json
import os
import re
import shutil
import tempfile
from pathlib import Path

PANEL_IDS = ("audio", "bluetooth", "clock", "monitor", "network", "power", "tailscale")


def replace_once(text, old, new, source):
    if text.count(old) != 1:
        raise RuntimeError(f"{source}: expected one {old!r}, found {text.count(old)}")
    return text.replace(old, new)


def same_tree(left, right):
    if not right.is_dir():
        return False
    left_files = {p.relative_to(left): p.read_bytes() for p in left.rglob("*") if p.is_file()}
    right_files = {p.relative_to(right): p.read_bytes() for p in right.rglob("*") if p.is_file()}
    return left_files == right_files


def patch_power_model(text, source):
    """Add the pre-Quattro Material Symbols battery ladder next to the Nerd Font one."""
    text = replace_once(
        text,
        "function modeLabel(device, onBattery, states, tr, rateFresh, limitState) {",
        """// Bar glyph: Material Symbols ligature names (pre-Quattro battery_android set).
// Kept separate from batteryIcon() because the panel hero still paints in the
// bar's Nerd Font.
function batteryGlyph(device, onBattery, states, rateFresh, limitState) {
  var d = device || {}
  if (!d.isPresent) return ""

  var percent = Math.round((d.percentage || 0) * 100)
  if (!onBattery && !chargeThresholdActive(d, onBattery, states, rateFresh, limitState)) return "battery_android_frame_bolt"
  if (percent >= 95) return "battery_android_full"
  if (percent >= 80) return "battery_android_6"
  if (percent >= 65) return "battery_android_5"
  if (percent >= 50) return "battery_android_4"
  if (percent >= 35) return "battery_android_3"
  if (percent >= 20) return "battery_android_2"
  if (percent >= 10) return "battery_android_1"
  return "battery_android_0"
}

function modeLabel(device, onBattery, states, tr, rateFresh, limitState) {""",
        source,
    )
    return replace_once(
        text,
        "    batteryIcon: batteryIcon,",
        "    batteryIcon: batteryIcon,\n    batteryGlyph: batteryGlyph,",
        source,
    )


def patch_power_panel(text, source):
    """Bar widget paints the Material Symbols glyph plus the percentage, as before Quattro."""
    text = replace_once(
        text,
        """  // With the percentage shown the button paints a text block wider than an
  // icon, so the open-panel mark takes the painted width instead of the
  // icon-sized fraction of the slot the fallback assumes.
  readonly property real openPanelIndicatorWidth: showPercentage && !button.vertical ? button.paintedContentWidth : 0""",
        """  readonly property bool batteryAlert: discharging && batteryFraction <= 0.15
  // Pre-Quattro bar tint: yellow saver, theme foreground balanced, green performance.
  readonly property color profileTint: {
    if (root.activeProfile === "power-saver") return "#e0af68"
    if (root.activeProfile === "performance") return "#9ece6a"
    return button.foreground
  }""",
        source,
    )
    text = replace_once(
        text,
        """  Process {
    id: batteryProc""",
        """  // activeProfile is only refreshed while the panel is open, but the bar tint
  // needs it always. powerprofilesd announces switches on the system bus, so
  // one long-lived monitor replaces polling powerprofilesctl on a timer.
  Process {
    running: true
    command: ["busctl", "get-property", "net.hadess.PowerProfiles", "/net/hadess/PowerProfiles", "net.hadess.PowerProfiles", "ActiveProfile"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var initial = text.match(/"([a-z-]+)"/)
        if (initial) root.activeProfile = initial[1]
      }
    }
  }

  Process {
    running: true
    command: ["gdbus", "monitor", "--system", "--dest", "net.hadess.PowerProfiles"]
    stdout: SplitParser {
      onRead: function(line) {
        var changed = String(line).match(/'ActiveProfile': <'([a-z-]+)'>/)
        if (changed) root.activeProfile = changed[1]
      }
    }
  }

  Process {
    id: batteryProc""",
        source,
    )
    text = replace_once(
        text,
        "  function modeLabel() {",
        """  function batteryGlyph() {
    return Model.batteryGlyph(UPower.displayDevice, root.discharging, upowerStates(), root.chargeRateFresh, root.activeChargeLimit)
  }

  function modeLabel() {""",
        source,
    )
    return replace_once(
        text,
        """  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.batteryIcon()
    labelText: root.showPercentage && !vertical ? Commons.I18n.formatNumber(Math.round(root.batteryFraction * 100)) + "%" : ""
    tooltipText: ""
    onPressed: function(b) {
      if (!root.batteryPresent) return
      if (b === Qt.RightButton) root.togglePercentage()
      else root.toggle()
    }
  }""",
        """  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    labelVisible: false
    hasVisualContent: root.batteryPresent
    fixedWidth: vertical ? -1 : content.implicitWidth + Style.spaceReal(9) * 2
    fixedHeight: vertical ? Style.bar.iconSlot : -1
    tooltipText: ""
    onPressed: function(b) {
      if (!root.batteryPresent) return
      if (b === Qt.RightButton) root.togglePercentage()
      else root.toggle()
    }

    Row {
      id: content
      anchors.centerIn: parent
      spacing: Style.space(3)

      Text {
        anchors.verticalCenter: parent.verticalCenter
        text: root.batteryGlyph()
        color: root.batteryAlert ? Commons.Color.urgent : root.profileTint
        // Material Symbols paint smaller than the Nerd Font glyphs the other
        // widgets use, so the icon runs a few px larger to match them.
        font.family: "Material Symbols Rounded"
        font.pixelSize: Style.bar.iconFont + 4
        font.variableAxes: ({ "FILL": 1 })
        // The Material Symbols ink box sits ~0.07em above the center of its
        // line box, so centering the Text leaves the battery riding high over
        // the percentage. Push it back down.
        anchors.verticalCenterOffset: Math.round(font.pixelSize * 0.07)
        renderType: Text.NativeRendering

        Behavior on color { ColorAnimation { duration: 160 } }
      }

      Text {
        visible: root.showPercentage && !button.vertical
        anchors.verticalCenter: parent.verticalCenter
        text: Commons.I18n.formatNumber(Math.round(root.batteryFraction * 100)) + "%"
        color: root.batteryAlert ? Commons.Color.urgent : root.profileTint
        font.family: button.fontFamily
        font.pixelSize: Style.font.body
        renderType: Text.NativeRendering

        Behavior on color { ColorAnimation { duration: 160 } }
      }
    }
  }""",
        source,
    )


def patch_monitor_panel(text, source):
    """Add a gamma slider beneath brightness, wired to hyprsunset.

    Backlight brightness bottoms out well above what a dark room wants; gamma
    (the CTM hyprsunset drives) takes it the rest of the way. The row behaves
    exactly like the brightness row, so it joins the same j/k cursor model.
    """
    text = replace_once(
        text,
        "  property bool brightnessAvailable: false\n",
        "  property bool brightnessAvailable: false\n"
        "  // Identity until hyprsunset answers; a stopped daemon means no CTM.\n"
        "  property int gammaPercent: 100\n",
        source,
    )
    text = replace_once(
        text,
        '    if (currentBrightness >= 0) list.push("brightness")\n',
        '    if (currentBrightness >= 0) list.push("brightness")\n'
        '    list.push("gamma")\n',
        source,
    )
    # One predicate now drives sectionCount/sectionFirstIndex/clampCursor.
    text = replace_once(
        text,
        '    return section === "textsize" || section === "brightness"\n',
        '    return section === "textsize" || section === "brightness" || section === "gamma"\n',
        source,
    )
    text = replace_once(
        text,
        "    if (focusSection === \"brightness\") {\n"
        "      if (current) adjustBrightness(current.name, delta * 5)\n"
        "    } else if (focusSection === \"textsize\") {",
        "    if (focusSection === \"brightness\") {\n"
        "      if (current) adjustBrightness(current.name, delta * 5)\n"
        "    } else if (focusSection === \"gamma\") {\n"
        "      adjustGamma(delta * 5)\n"
        "    } else if (focusSection === \"textsize\") {",
        source,
    )
    text = replace_once(
        text,
        "  function refresh() {\n    if (!stateProc.running) stateProc.running = true\n  }",
        "  function refresh() {\n"
        "    if (!stateProc.running) stateProc.running = true\n"
        "    if (!gammaProc.running) gammaProc.running = true\n"
        "  }",
        source,
    )
    text = replace_once(
        text,
        "  function previewBrightness(name, value) {",
        """  function clampGamma(value) {
    // Floor at 10%: below that the screen is unreadable and the slider is the
    // only way back up.
    return Math.max(10, Math.min(100, Math.round(value)))
  }

  function setGamma(value) {
    root.gammaPercent = root.clampGamma(value)
    // Drags are debounced to ~180ms and every release writes again, so a
    // dropped in-flight write costs nothing.
    if (setGammaProc.running) return
    setGammaProc.command = ["hyprsunset-gamma-display", "--no-osd", String(root.gammaPercent)]
    setGammaProc.running = true
  }

  function previewGamma(value) {
    root.gammaPercent = root.clampGamma(value)
    gammaDebounce.restart()
  }

  function adjustGamma(delta) {
    if (focusSection !== "gamma") return
    setGamma(root.gammaPercent + delta)
  }

  function previewBrightness(name, value) {""",
        source,
    )
    text = replace_once(
        text,
        "  Timer {\n    id: brightnessDebounce",
        """  Process {
    id: gammaProc
    command: ["hyprctl", "hyprsunset", "gamma"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var parsed = parseInt(String(text || "").trim(), 10)
        // Daemon not running yet -> nothing is dimming the screen.
        root.gammaPercent = isNaN(parsed) ? 100 : root.clampGamma(parsed)
      }
    }
  }

  Timer {
    id: gammaDebounce
    interval: 180
    repeat: false
    onTriggered: root.setGamma(root.gammaPercent)
  }

  Process {
    id: setGammaProc
    stdout: StdioCollector { waitForEnd: true }
  }

  Timer {
    id: brightnessDebounce""",
        source,
    )
    return replace_once(
        text,
        "          // ---------- Text size ----------",
        """          // ---------- Gamma ----------
          PanelSeparator {
            foreground: root.bar.foreground
          }

          Column {
            width: parent.width
            spacing: Style.space(6)

            Item {
              width: parent.width
              implicitHeight: Math.max(gammaHeader.implicitHeight, gammaValueText.implicitHeight)

              PanelSectionHeader {
                id: gammaHeader
                text: "GAMMA"
                foreground: root.bar.foreground
                fontFamily: root.bar.fontFamily
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
              }

              Text {
                id: gammaValueText
                textFormat: Text.PlainText
                text: Commons.I18n.formatNumber(Math.round(gammaSlider.dragging ? gammaSlider.liveValue : root.gammaPercent)) + "%"
                color: Qt.darker(root.bar.foreground, 1.4)
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
                anchors.right: parent.right
                anchors.rightMargin: Style.space(6)
                anchors.verticalCenter: parent.verticalCenter
              }
            }

            CursorSurface {
              id: gammaRow
              width: parent.width
              height: gammaSlider.implicitHeight + Style.spacing.controlGap
              hasCursor: root.cursorActive && root.focusSection === "gamma" && root.selectedIndex === -1
              onHasCursorChanged: if (hasCursor) root.ensureCursorVisible(gammaRow)
              foreground: root.bar.foreground
              outline: true

              PanelSlider {
                id: gammaSlider
                bar: root.bar
                anchors.fill: parent
                anchors.leftMargin: Style.space(6)
                anchors.rightMargin: Style.space(6)
                minimum: 10
                maximum: 100
                step: 1
                value: root.gammaPercent
                integer: true
                onMoved: function(v) { root.previewGamma(v) }
                onReleased: function(v) {
                  gammaDebounce.stop()
                  root.setGamma(v)
                }
              }

              HoverHandler {
                onHoveredChanged: if (hovered) root.pointAt("gamma", -1)
              }
            }
          }

          // ---------- Text size ----------""",
        source,
    )


def build_frame_panel(keyboard_path):
    """Transform stock KeyboardPanel.qml into FramePanel.qml in one pass.

    Attached drawers hang from the opaque top strip (Commons.Color.bar.background);
    floating cards render on the frosted PondCard surface with 20px corners."""
    keyboard = keyboard_path.read_text()
    keyboard = replace_once(
        keyboard, "import qs.Commons\n", "import qs.Commons\nimport qs.Ui\n", keyboard_path
    )
    keyboard = replace_once(
        keyboard,
        "  property var borderSpec: Border.surfaceSpec(\"popups\", \"border\", Commons.Color.popups.border, Math.max(1, Style.space(2)))\n",
        "",
        keyboard_path,
    )
    keyboard = replace_once(
        keyboard,
        "  property int gap: Style.gapsOut  // distance between bar edge and panel",
        """  property int gap: attached ? -1 : (bar && bar.transparent === true ? 0 : frameInset)  // -1 overlaps the strip; 0 under a clear bar matches the window gap there (andres.desktop-frame clearBarGap)
  property int frameInset: 10  // matches Hyprland gaps_out
  // Hangs from the black strip only on an opaque top bar. A clear bar or one
  // on another edge has no strip to grow from, so the card floats instead.
  readonly property bool attached: barPos === "top" && !(bar && bar.transparent === true)
  readonly property bool attachedRight: attached
    && Math.abs(cardOrigin.x + contentWidth - (screenW - frameInset)) < 2
  // Pond look for floating cards: frosted slate surface, 20px corners.
  readonly property int pondRadius: Style.space(20)
  readonly property int pondShadowPad: Style.space(56)
  readonly property bool reduceMotion: Quickshell.env("DESKTOP_FRAME_REDUCED_MOTION") === "1"
  // Keep reveal imperative: mapping and animating in the same turn lets
  // Wayland miss the first (and fastest) OutExpo frames on a fresh open.
  property real reveal: 0

  Behavior on reveal {
    NumberAnimation {
      duration: root.reduceMotion ? 0 : (root.open ? 280 : 180)
      easing.type: root.open ? Easing.OutCubic : Easing.OutExpo
    }
  }""",
        keyboard_path,
    )
    keyboard = replace_once(
        keyboard,
        """  function beginFocusPrime() {
    if (open && backingWindowVisible) focusPrimeTimer.restart()
  }""",
        """  function beginFocusPrime() {
    if (open && backingWindowVisible) focusPrimeTimer.restart()
  }

  // Fresh surfaces mount at reveal=0, then wait one frame before growing
  // down from the bar. Reopening a still-mapped closing surface reverses
  // immediately from its current height instead of flashing closed first.
  function beginReveal() {
    if (!open) return
    if (reduceMotion || reveal > 0) {
      reveal = 1
    } else if (backingWindowVisible) {
      openRevealTimer.restart()
    }
  }""",
        keyboard_path,
    )
    keyboard = replace_once(
        keyboard,
        "  onBackingWindowVisibleChanged: beginFocusPrime()",
        """  onBackingWindowVisibleChanged: {
    beginFocusPrime()
    if (backingWindowVisible) beginReveal()
  }""",
        keyboard_path,
    )
    keyboard = replace_once(
        keyboard,
        """  onOpenChanged: {
    heightLive = false
    if (open) {
      heightSettle.restart()
      if (content) contentRequested = true
      focusPrimed = false
      beginFocusPrime()""",
        """  onOpenChanged: {
    heightLive = false
    if (open) {
      heightSettle.restart()
      if (content) contentRequested = true
      focusPrimed = false
      beginFocusPrime()
      beginReveal()""",
        keyboard_path,
    )
    keyboard = replace_once(
        keyboard,
        """    } else {
      focusPrimeTimer.stop()
      focusPrimed = false
    }
    if (!bar) return""",
        """    } else {
      openRevealTimer.stop()
      reveal = 0
      focusPrimeTimer.stop()
      focusPrimed = false
    }
    if (!bar) return""",
        keyboard_path,
    )
    keyboard = replace_once(
        keyboard,
        """  Timer {
    id: focusPrimeTimer""",
        """  Timer {
    id: openRevealTimer
    interval: 16
    onTriggered: if (root.open) root.reveal = 1
  }

  Timer {
    id: focusPrimeTimer""",
        keyboard_path,
    )
    keyboard = replace_once(
        keyboard,
        """      // Fades in with the morph, done by the time the card has mostly landed.
      opacity: Math.min(1, root.morph * 1.6)
""",
        """      // Panel itself grows from the bar; content follows by a few pixels and
      // fades in, preventing the first clipped text row from popping onscreen.
      // A same-section switch still fades content in with the card morph.
      opacity: (root.reduceMotion ? 1 : Math.min(1, root.reveal * 1.7))
        * Math.min(1, root.morph * 1.6)
      transform: Translate {
        y: root.reduceMotion ? 0 : -(1 - root.reveal) * Style.space(8)
      }
""",
        keyboard_path,
    )
    keyboard = replace_once(
        keyboard,
        "  visible: open || card.opacity > 0 || popoutSwitching",
        "  visible: open || reveal > 0 || popoutSwitching",
        keyboard_path,
    )
    keyboard = replace_once(
        keyboard,
        """  readonly property real availableCardHeight: screenH > 0
    ? Math.max(120, screenH - ((barPos === "top" || barPos === "bottom") ? barThickness + gap + margin : margin * 2))
    : 0
  readonly property real verticalContentInset: padding * 2 + Border.top(borderSpec) + Border.bottom(borderSpec)""",
        """  readonly property real availableCardHeight: screenH > 0
    ? Math.max(120, screenH - ((barPos === "top" || barPos === "bottom")
      ? barThickness + gap + (attached ? frameInset + Style.cornerRadius : margin)
      : margin * 2))
    : 0
  readonly property real verticalContentInset: padding * 2""",
        keyboard_path,
    )
    keyboard = replace_once(
        keyboard,
        "    x = Math.max(margin, Math.min(x, screenW - contentWidth - margin))",
        """    var rightMargin = attached ? frameInset : margin
    x = Math.max(margin, Math.min(x, screenW - contentWidth - rightMargin))""",
        keyboard_path,
    )
    keyboard = replace_once(
        keyboard,
        """  // Where the card grows from, in its own coordinates: the point on its
  // bar-facing edge nearest the icon it hangs from.
  readonly property point growOrigin: {
    var x = Math.max(0, Math.min(anchorScreenPos.x + anchorW / 2 - cardOrigin.x, contentWidth))
    var y = Math.max(0, Math.min(anchorScreenPos.y + anchorH / 2 - cardOrigin.y, drawnHeight))
    if (barPos === "bottom") return Qt.point(x, drawnHeight)
    if (barPos === "left") return Qt.point(0, y)
    if (barPos === "right") return Qt.point(contentWidth, y)
    return Qt.point(x, 0)
  }

""",
        "",
        keyboard_path,
    )
    keyboard = replace_once(
        keyboard,
        """  // Already true as `open` flips, before onOpenChanged marks the switch, so
  // the card never starts growing in on top of the morph. Only a takeover in
  // the same section morphs; across sections the card grows in as usual.
  readonly property bool takingOver: !!bar && !!bar.activePopout && bar.activePopout !== coordinatorKey
    && typeof bar.popoutCardFor === "function" && !!bar.popoutCardFor(coordinatorKey)

""",
        "",
        keyboard_path,
    )
    keyboard = replace_once(
        keyboard,
        "  // --- card ----------------------------------------------------------------\n\n  BorderSurface {",
        """  // --- card ----------------------------------------------------------------

  Item {
    id: revealClip
    x: 0
    y: root.cardOrigin.y
    width: root.screenW
    // Floating, the clip also leaves room below the card for its Pond shadow.
    height: Math.round((root.drawnHeight + Style.cornerRadius + (root.attached ? 0 : root.pondShadowPad)) * root.reveal)
    clip: true
  }

  FrameJoin {
    parent: revealClip
    visible: root.attached
    x: card.x - width + 2
    y: 0
    opacity: card.opacity
    cornerRadius: Style.cornerRadius
    frameColor: Commons.Color.bar.background
  }

  FrameJoin {
    id: topRightFrameJoin
    parent: revealClip
    visible: root.attached && !root.attachedRight
    x: card.x + card.width - 2
    y: 0
    opacity: card.opacity
    cornerRadius: Style.cornerRadius
    frameColor: Commons.Color.bar.background
    transform: Scale { origin.x: topRightFrameJoin.width / 2; xScale: -1 }
  }

  // A panel pinned to the right runs into the screen edge instead: the strip
  // bridges the gaps_out inset, and the fillet below curves into the edge.
  Rectangle {
    parent: revealClip
    visible: root.attachedRight
    x: card.x + card.width - 2
    y: 0
    width: root.frameInset + 2
    height: card.height
    color: Commons.Color.bar.background
    opacity: card.opacity
  }

  FrameJoin {
    parent: revealClip
    visible: root.attachedRight
    x: root.screenW - width
    y: card.height - 2
    opacity: card.opacity
    cornerRadius: Style.cornerRadius
    frameColor: Commons.Color.bar.background
  }

  // Frosted Pond surface under a floating card; the card only clips content.
  PondCard {
    parent: revealClip
    // Re-parenting doesn't keep declaration order; pin the surface under the card.
    z: -1
    visible: !root.attached
    x: card.x
    y: card.y
    width: card.width
    height: card.height
    radius: root.pondRadius
  }

  BorderSurface {
    parent: revealClip""",
        keyboard_path,
    )
    keyboard = replace_once(
        keyboard,
        """  BorderSurface {
    parent: revealClip
    id: card
    x: root.morphed(root.morphFrom.x, root.cardOrigin.x)
    y: root.morphed(root.morphFrom.y, root.cardOrigin.y)""",
        """  BorderSurface {
    parent: revealClip
    id: card
    x: root.morphed(root.morphFrom.x, root.cardOrigin.x)
    y: 0""",
        keyboard_path,
    )
    # 4.5 fades and scales the card in; the frame reveal clip replaces both.
    keyboard = replace_once(
        keyboard,
        """    color: Commons.Color.popups.background
    borderSpec: root.borderSpec
    padding: root.padding
    radius: Style.cornerRadius

    // The card fades in as it grows out of the bar from just under full size,
    // toward the icon it hangs from, and goes in two thirds of the time. On a
    // switch within a section of the bar it doesn't: the card morphs over from
    // the last one.
    property real shown: root.open || root.popoutSwitching ? 1 : 0
    Behavior on shown {
      id: showing
      // The card giving way on a switch still fades out, briefly over the one
      // taking its place, so there's no empty frame while that one maps.
      enabled: !root.takingOver && !(root.popoutSwitching && root.morph < 1)
      NumberAnimation {
        duration: Style.duration(showing.targetValue > 0 ? 180 : 120)
        easing.type: Easing.Bezier
        easing.bezierCurve: Style.easeOut
      }
    }
    opacity: shown
    transform: Scale {
      origin.x: root.growOrigin.x
      origin.y: root.growOrigin.y
      xScale: 0.97 + 0.03 * card.shown
      yScale: 0.97 + 0.03 * card.shown
    }
""",
        """    color: root.attached ? Commons.Color.bar.background : "transparent"
    borderSpec: Border.none()
    padding: root.padding
    radius: root.attached ? Style.cornerRadius : root.pondRadius
    topLeftRadius: root.attached ? 0 : root.pondRadius
    topRightRadius: root.attached ? 0 : root.pondRadius
    bottomRightRadius: root.attachedRight ? 0 : (root.attached ? Style.cornerRadius : root.pondRadius)
    opacity: 1
""",
        keyboard_path,
    )
    return replace_once(
        keyboard,
        "  readonly property real _barStripSize: bar ? barThickness + gap : 0",
        "  readonly property real _barStripSize: bar ? barThickness + Math.min(gap, 0) : 0",
        keyboard_path,
    )


# Bar.qml treats zero as "use the default mark" but rounds a positive
# extent to whole pixels. Suppress the mark without changing panel identity,
# which the bar also uses for keyboard navigation and click-away dismissal.
NO_MARK = """  readonly property real openPanelIndicatorWidth: 0.1
  readonly property real openPanelIndicatorHeight: 0.1"""


def build_pond_switch(source):
    """Keep upstream switch geometry, interaction, accessibility and RTL."""
    text = replace_once(source.read_text(), "import QtQuick", "import QtQuick\nimport qs.Ui", source)
    text = replace_once(
        text,
        """    color: root.checked
      ? Style.selectedFillFor(root.foreground, root.accent)
      : Style.normalFillFor(root.foreground, root.accent)""",
        '    color: root.checked ? "#d9c1fa" : Qt.rgba(0.9, 0.92, 0.97, 0.16)',
        source,
    )
    return replace_once(
        text,
        "root.checked ? Style.selectedStateColor(root.foreground, root.accent) : Qt.darker(root.foreground, 1.25)",
        'root.checked ? "#241c34" : "#e7ebf1"',
        source,
    )


def polish_audio(text, source):
    # Tighten the stream list so two sources still fit under three outputs
    # and two inputs. Preserve the slider hit areas and the scrolling fallback.
    text = replace_once(text, "streamColumn.implicitHeight + Style.spacing.xl",
                        "streamColumn.implicitHeight + Style.space(4)", source)
    for kind in ("sink", "source"):
        text = replace_once(
            text,
            f"implicitHeight: {kind}Inner.implicitHeight + Style.spacing.xl",
            f"""implicitHeight: {kind}Inner.implicitHeight + Style.space(11)
    radius: Style.space(10)

    Text {{
      visible: {kind}Row.isActive
      anchors.right: parent.right
      anchors.rightMargin: Style.space(10)
      anchors.verticalCenter: parent.verticalCenter
      text: "check"
      font.family: "Material Symbols Rounded"
      font.pixelSize: Style.font.iconLarge
      color: "#fafbff"
    }}""", source)
        text = replace_once(
            text,
            f"""font.bold: {kind}Row.isActive
        elide: Text.ElideRight
        width: parent.width - Style.space(22) - Style.space(8)""",
            f"""font.weight: {kind}Row.isActive ? Font.DemiBold : Font.Normal
        elide: Text.ElideRight
        width: Math.max(0, parent.width - Style.space(30) - ({kind}Row.isActive ? Style.space(28) : 0))""",
            source,
        )
    return text


def polish_clock(text, source):
    text = replace_once(text, "font.pixelSize: 48", "font.pixelSize: 32", source)
    text = replace_once(text, "font.family: root.contentFontFamily\n                font.pixelSize: 52",
                        'font.family: "DM Sans"\n                font.pixelSize: 35', source)
    text = replace_once(text, "spacing: Style.space(22)", "spacing: Style.space(14)", source)
    text = replace_once(text, "text: root.monthYearLabel.toUpperCase()", "text: root.monthYearLabel", source)
    text = replace_once(text, "width: Style.space(130)", "width: parent.width - Style.space(80)", source)
    text = replace_once(
        text,
        """                      // Today is outlined, not filled: a lit-up block shouts
                      // over a grid this quiet.
                      color: "transparent"
                      border.width: modelData.today ? Style.spacing.hairline : 0
                      border.color: Style.normalBorderFor(root.contentForeground, Commons.Color.accent)""",
        """                      color: "transparent"

                      Rectangle {
                        visible: modelData.today
                        anchors.centerIn: parent
                        width: Style.space(36)
                        height: Style.space(28)
                        radius: height / 2
                        color: "#d9c1fa"
                      }""", source)
    text = replace_once(text, "color: modelData.inMonth",
                        'color: modelData.today ? "#1a1426" : modelData.inMonth', source)
    text = text.replace("Qt.darker(root.contentForeground, 2.2)", "Util.alpha(root.contentForeground, 0.7)")
    text = re.sub(r"Qt\.darker\(root\.contentForeground, 1\.\d+\)", '"#e2e3ea"', text)
    return re.sub(r'font\.family: root.contentFontFamily(?=\s+font\.pixelSize: Style\.font\.(?:caption|body)\s+font\.letterSpacing: 1)',
                  'font.family: "DM Sans"', text)


def polish_panel(text, panel_id, source):
    # Only the popup uses proportional labels. Leave bar widgets, icon fonts
    # and numeric readouts alone.
    if panel_id == "clock":
        return polish_clock(text, source)
    text = replace_once(text, "  id: root\n", f"  id: root\n{NO_MARK}\n", source)
    header, body = text.split("  FramePanel {", 1)
    body = body.replace("ToggleSwitch {", "PondSwitch {")
    body = re.sub(r"^( +)PanelSlider \{", r'\1PanelSlider {\n\1  fillColor: "#dfc9ff"', body, flags=re.M)
    body = re.sub(r"^( +)PanelSectionHeader \{",
                  r'\1PanelSectionHeader {\n\1  color: "#e7e6ed"\n\1  font.letterSpacing: 1', body, flags=re.M)
    body = re.sub(r'fontFamily: root\.(?:bar\.)?fontFamily', 'fontFamily: "DM Sans"', body)
    body = re.sub(r'font\.family: root\.(?:bar\.)?fontFamily(?=\s+font\.pixelSize: Style\.font\.body\b)',
                  'font.family: "DM Sans"', body)
    body = re.sub(r"color: Qt\.darker\(root\.bar\.foreground, 1\.[45]\)", 'color: "#e2e3ea"', body)
    if panel_id in ("audio", "power"):
        body = replace_once(body, "spacing: Style.space(14)", "spacing: Style.space(11)", source)
    if panel_id in ("audio", "power", "bluetooth"):
        body = replace_once(body, ".toUpperCase()", "", source)
    if panel_id == "network":
        body = body.replace("root.connectionPhrase.toUpperCase()", "root.connectionPhrase")
    if panel_id in ("audio", "power", "bluetooth", "monitor", "network"):
        body = re.sub(r'font\.family: root\.bar\.fontFamily\n( +)font\.pixelSize: Style\.font\.title\n\1font\.bold: true',
                      r'font.family: "DM Sans"\n\1font.pixelSize: Style.font.heading + 1\n\1font.weight: Font.DemiBold', body)
        body = re.sub(r'font\.family: root\.bar\.fontFamily\n( +)font\.pixelSize: Style\.font\.caption\n\1font\.bold: true\n\1font\.letterSpacing: 1.2',
                      r'font.family: "DM Sans"\n\1font.pixelSize: Style.font.body', body)
    if panel_id == "audio":
        body = polish_audio(body, source)
        body = re.sub(r'font\.pixelSize: Style\.font\.body(?=\s+font\.(?:weight|bold): (?:sink|source|stream)Row\.isActive)',
                      'font.pixelSize: Style.font.title', body)
    if panel_id == "power":
        body = replace_once(body, "levelHeight: Style.space(36)", "levelHeight: Style.space(26)", source)
        body = replace_once(body, """    opacity: 0.6
    font.family: root.bar.fontFamily
    font.pixelSize: Style.font.bodySmall""", """    opacity: 0.92
    font.family: "DM Sans"
    font.pixelSize: Style.font.subtitle""", source)
        body = replace_once(body, "                  font.italic: true\n", "", source)
        body = replace_once(body, "active: root.activeProfile === modelData",
                            "selected: root.activeProfile === modelData", source)
        body = body.replace("Math.round(limitLabel.font.pixelSize * 1.2)", "Style.space(17)")
    return header + "  FramePanel {" + body


def install():
    shell_root = Path(os.environ.get("OMARCHY_SHELL_ROOT", "/usr/share/omarchy/shell"))
    config_root = Path(os.environ.get("OMARCHY_CONFIG_ROOT", Path.home() / ".config/omarchy"))
    frame_join = Path(__file__).parent / "plugins/andres.tray/FrameJoin.qml"
    pond_card = Path(__file__).parent / "plugins/andres.tray/PondCard.qml"

    keyboard = build_frame_panel(shell_root / "Ui/KeyboardPanel.qml")

    plugins_dir = config_root / "plugins"
    plugins_dir.mkdir(parents=True, exist_ok=True)
    for panel_id in PANEL_IDS:
        source = shell_root / "plugins/panels" / panel_id
        target = plugins_dir / f"andres.{panel_id}"
        # Stage outside watched plugin tree; copying files there would trigger a
        # reload for every partial file instead of one finished directory swap.
        with tempfile.TemporaryDirectory(dir=config_root, prefix=f".panel-{panel_id}.") as tmp:
            staged = Path(tmp) / target.name
            shutil.copytree(source, staged)

            panel_path = staged / "Panel.qml"
            panel = replace_once(
                panel_path.read_text(), "  KeyboardPanel {", "  FramePanel {", panel_path
            )
            if panel_id == "monitor":
                panel = patch_monitor_panel(panel, panel_path)
            if panel_id == "power":
                panel = patch_power_panel(panel, panel_path)
                model_path = staged / "Model.js"
                model_path.write_text(patch_power_model(model_path.read_text(), model_path))
            panel = polish_panel(panel, panel_id, panel_path)
            if "PondSwitch {" in panel:
                (staged / "PondSwitch.qml").write_text(build_pond_switch(shell_root / "Ui/ToggleSwitch.qml"))
            if panel_id == "clock":
                widget = staged / "BarWidget.qml"
                clock = replace_once(
                    "import Quickshell\n" + widget.read_text(),
                    "  implicitWidth: button.implicitWidth",
                    """  // The slot drives the pill and its neighbours together.
  readonly property int resizeDuration: Quickshell.env("DESKTOP_FRAME_REDUCED_MOTION") === "1"
    ? 0 : Style.duration(190)
  property real drawnExtent: button.implicitWidth
  Behavior on drawnExtent {
    enabled: !root.vertical && root.resizeDuration > 0
    NumberAnimation { duration: root.resizeDuration; easing.type: Easing.OutCubic }
  }
  implicitWidth: drawnExtent
  clip: !vertical""",
                    widget,
                )
                clock = replace_once(
                    clock,
                    "    id: button\n    anchors.fill: parent",
                    """    id: button
    // Pin the time to the fixed edge as longer date formats slide into view.
    width: implicitWidth
    height: parent.height
    x: root.fixedEdge === "end" ? parent.width - width
      : root.fixedEdge === "start" ? 0 : (parent.width - width) / 2""",
                    widget,
                )
                clock = replace_once(
                    clock,
                    '    text: root.vertical ? "" : root.displayText',
                    """    text: root.vertical ? "" : root.displayText
    // Align the clock with the battery digits by one physical pixel.
    readonly property real opticalOffset: root.vertical ? 0 : 1 / Screen.devicePixelRatio
    transform: Translate {
      x: button.opticalOffset
      y: -button.opticalOffset
    }""",
                    widget,
                )
                start = clock.index("  // The clock fills more slot")
                end = clock.index("  // Forwarded so", start)
                widget.write_text(clock[:start] + NO_MARK + "\n\n" + clock[end:])
            panel_path.write_text(panel)
            (staged / "FramePanel.qml").write_text(keyboard)
            shutil.copy2(frame_join, staged / "FrameJoin.qml")
            shutil.copy2(pond_card, staged / "PondCard.qml")

            manifest_path = staged / "manifest.json"
            manifest = json.loads(manifest_path.read_text())
            source_id = f"omarchy.{panel_id}"
            manifest["id"] = f"andres.{panel_id}"
            manifest["name"] = f"Framed {manifest['name']}"
            manifest.setdefault("barWidget", {})["displayName"] = manifest["name"]
            manifest["omarchy"] = {"clonedFrom": source_id}
            manifest_path.write_text(json.dumps(manifest, indent=2) + "\n")

            if same_tree(staged, target):
                continue
            if target.exists():
                shutil.rmtree(target)
            staged.rename(target)
            print(target)


if __name__ == "__main__":
    install()
