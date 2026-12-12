#!/usr/bin/env bash
# Compile plugin components with real Quickshell types, without creating their
# objects, windows, notification servers, or idle timers.
set -euo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
for module in Commons Ui services; do
  ln -s "/usr/share/omarchy/shell/$module" "$WORK/$module"
done
# Compile generated clones too. A successful text patch can still bind a
# property the current shell no longer exposes or miss a local QML import.
OMARCHY_CONFIG_ROOT="$WORK/generated" python "$ROOT/system/omarchy/install-framed-panels.py" >/dev/null
cat >"$WORK/shell.qml" <<'QML'
import QtQuick
import Quickshell

ShellRoot {
  Timer {
    interval: 1
    running: true
    onTriggered: {
      var files = ["andres.desktop-frame/FrameService.qml", "andres.pill/Pill.qml",
                   "andres.menu/Menu.qml", "andres.notifications/Service.qml",
                   "andres.notifications/Toast.qml",
                   "andres.notifications/components/RecordingNotificationCard.qml",
                   "andres.idle/Service.qml", "andres.tray/Tray.qml",
                   "andres.workspaces/Workspaces.qml"]
      var paths = files.map(file => Quickshell.env("SMOKE_CONFIG_ROOT") + "/system/omarchy/plugins/" + file)
      var generated = Quickshell.env("SMOKE_PANELS")
      for (var id of ["audio", "bluetooth", "clock", "monitor", "network", "power", "tailscale"])
        paths.push(generated + "/andres." + id + "/Panel.qml")
      paths.push(generated + "/andres.clock/BarWidget.qml")
      for (var path of paths) {
        var component = Qt.createComponent("file://" + path, Component.PreferSynchronous)
        if (component.status !== Component.Ready) {
          console.error("QML_CHECK_FAILED " + path + ": " + component.errorString())
          Qt.quit()
          return
        }
      }
      console.log("QML_CHECK_PASSED")
      Qt.quit()
    }
  }
}
QML
status=0
SMOKE_CONFIG_ROOT="$ROOT" SMOKE_PANELS="$WORK/generated/plugins" QS_NO_RELOAD_POPUP=1 QT_QPA_PLATFORM=wayland \
  timeout 20 quickshell --no-color --path "$WORK" >"$WORK/output" 2>&1 || status=$?
if (( status != 0 )) || ! grep -q 'QML_CHECK_PASSED' "$WORK/output"; then
  cat "$WORK/output" >&2
  exit 1
fi
echo 'Omarchy QML runtime compilation passed'
