#!/usr/bin/env bash
set -euo pipefail
trap 'printf "smoke failed at line %s: %s\n" "$LINENO" "$BASH_COMMAND" >&2' ERR

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SMOKE_TMP="$(mktemp -d)"
trap 'rm -rf "$SMOKE_TMP"' EXIT

for script in "$ROOT/1 SoftwareInstall.sh" "$ROOT/2 Fonts.sh" "$ROOT/3 Git.sh" \
  "$ROOT/4 ConfigFiles.sh" "$ROOT/5 Keys.sh" "$ROOT/bootstrap.sh" \
  "$ROOT"/bin/* "$ROOT"/system/omarchy/hooks/*.d/* \
  "$ROOT/tests/bootstrap.sh" "$ROOT/tests/software-install.sh"; do
  # bin/ also contains Python helpers. Only shell scripts belong in bash -n.
  IFS= read -r shebang <"$script"
  case "$shebang" in
    '#!'*bash*|'#!'*/sh|'#!'*'env sh') bash -n "$script" ;;
  esac
done
# Sourced modules have no shebang, so the loop above skips them.
shopt -s nullglob
for module in "$ROOT"/scripts/lib/*.sh "$ROOT"/scripts/install/*.sh "$ROOT"/scripts/apply/*.sh; do
  bash -n "$module"
done
shopt -u nullglob
sh -n "$ROOT/bootstrap.sh"
python3 "$ROOT/tests/config-json.py"
bash "$ROOT/tests/bootstrap.sh"
bash "$ROOT/tests/software-install.sh"
bash "$ROOT/tests/laptop.sh"
python -m json.tool "$ROOT/system/omarchy/shell.json" >/dev/null
python - "$ROOT/system/omarchy/install-framed-panels.py" <<'PY'
import sys
compile(open(sys.argv[1]).read(), sys.argv[1], "exec")
PY
if [[ -f /usr/share/omarchy/shell/Ui/KeyboardPanel.qml ]]; then
  framed_panels_tmp="$(mktemp -d)"
  OMARCHY_CONFIG_ROOT="$framed_panels_tmp" python "$ROOT/system/omarchy/install-framed-panels.py"
  test -z "$(OMARCHY_CONFIG_ROOT="$framed_panels_tmp" python "$ROOT/system/omarchy/install-framed-panels.py")"
  for panel in audio bluetooth clock monitor network power tailscale; do
    python -m json.tool "$framed_panels_tmp/plugins/andres.$panel/manifest.json" >/dev/null
    grep -q '  FramePanel {' "$framed_panels_tmp/plugins/andres.$panel/Panel.qml"
    grep -q 'property int gap: attached ? -1' "$framed_panels_tmp/plugins/andres.$panel/FramePanel.qml"
    grep -q 'bottomRightRadius: root.attachedRight ? 0' "$framed_panels_tmp/plugins/andres.$panel/FramePanel.qml"
    grep -A4 'id: card' "$framed_panels_tmp/plugins/andres.$panel/FramePanel.qml" | grep -q 'y: 0'
    grep -q 'id: revealClip' "$framed_panels_tmp/plugins/andres.$panel/FramePanel.qml"
    grep -q 'id: openRevealTimer' "$framed_panels_tmp/plugins/andres.$panel/FramePanel.qml"
    grep -q 'duration: root.reduceMotion ? 0' "$framed_panels_tmp/plugins/andres.$panel/FramePanel.qml"
    grep -q 'easing.type: root.open ? Easing.OutCubic : Easing.OutExpo' "$framed_panels_tmp/plugins/andres.$panel/FramePanel.qml"
  done
  # Hand-shipped tray FramePanel must stay byte-identical to generated ones.
  cmp -s "$framed_panels_tmp/plugins/andres.audio/FramePanel.qml" \
    "$ROOT/system/omarchy/plugins/andres.tray/FramePanel.qml"
  # Clock belongs against right frame like neighboring status panels, not centered.
  grep -q 'centerOnBar: false' "$framed_panels_tmp/plugins/andres.clock/Panel.qml"
  ! grep -q 'centerOnBar: true' "$framed_panels_tmp/plugins/andres.clock/Panel.qml"
  # The gamma row is patched onto the stock Display panel. An upstream rename must
  # fail here rather than quietly ship a panel with the slider missing.
  grep -q 'text: "GAMMA"' "$framed_panels_tmp/plugins/andres.monitor/Panel.qml"
  grep -q '"hyprsunset-gamma-display", "--no-osd"' "$framed_panels_tmp/plugins/andres.monitor/Panel.qml"
  rm -rf "$framed_panels_tmp"
fi
# Every plugin folder is installed by one glob in the installer, so the only
# per-plugin risk left is a plugin that is shipped but never enabled in shell.json.
grep -q 'omarchy/plugins/andres\.\*' "$ROOT/scripts/apply/dotfiles.sh"
grep -q 'andres.notifications ]] && continue' "$ROOT/scripts/apply/dotfiles.sh"
grep -q 'andres.notifications' "$ROOT/scripts/apply/generated.sh"
grep -q 'notifications_changed=1' "$ROOT/scripts/apply/generated.sh"
# Shared helper QML files duplicated across plugins must stay byte-identical.
cmp -s "$ROOT/system/omarchy/plugins/andres.menu/PondCard.qml" "$ROOT/system/omarchy/plugins/andres.notifications/PondCard.qml"
cmp -s "$ROOT/system/omarchy/plugins/andres.menu/PondCard.qml" "$ROOT/system/omarchy/plugins/andres.tray/PondCard.qml"
cmp -s "$ROOT/system/omarchy/plugins/andres.desktop-frame/FrameJoin.qml" "$ROOT/system/omarchy/plugins/andres.notifications/FrameJoin.qml"
cmp -s "$ROOT/system/omarchy/plugins/andres.desktop-frame/FrameJoin.qml" "$ROOT/system/omarchy/plugins/andres.tray/FrameJoin.qml"
cmp -s "$ROOT/system/omarchy/plugins/andres.pill/Pond.qml" "$ROOT/system/omarchy/plugins/andres.workspaces/Pond.qml"
cmp -s "$ROOT/system/omarchy/plugins/andres.pill/PondSurface.qml" "$ROOT/system/omarchy/plugins/andres.workspaces/PondSurface.qml"
for plugin in "$ROOT"/system/omarchy/plugins/andres.*; do
  python -m json.tool "$plugin/manifest.json" >/dev/null
  grep -q "\"id\": \"$(basename "$plugin")\"" "$ROOT/system/omarchy/shell.json"
  if command -v omarchy-plugin-validate >/dev/null 2>&1; then
    omarchy-plugin-validate "$plugin"
  fi
done
# App-provided StatusNotifier menus and tray management must share framed-panel
# geometry. Config replay uses rsync --delete, so missing helpers here would both
# restore PopupCard and remove working live files after every Omarchy update.
tray_plugin="$ROOT/system/omarchy/plugins/andres.tray"
test -f "$tray_plugin/FramePanel.qml"
test -f "$tray_plugin/FrameJoin.qml"
test "$(grep -c '^  FramePanel {' "$tray_plugin/Tray.qml")" -eq 2
! grep -q '^  PopupCard {' "$tray_plugin/Tray.qml"
grep -q 'property int gap: attached ? -1' "$tray_plugin/FramePanel.qml"
grep -q 'id: openRevealTimer' "$tray_plugin/FramePanel.qml"
grep -q 'easing.type: root.open ? Easing.OutCubic : Easing.OutExpo' "$tray_plugin/FramePanel.qml"
grep -q 'id: clipper' "$ROOT/system/omarchy/plugins/andres.notifications/Service.qml"
grep -q 'onRecordingAction:' "$ROOT/system/omarchy/plugins/andres.notifications/Service.qml"
python -c 'import sys, tomllib; tomllib.load(open(sys.argv[1], "rb"))' "$ROOT/system/omarchy/shell.toml"
for lua in "$ROOT"/system/hypr/*.lua; do luac -p "$lua"; done
test -f "$ROOT/theme/fonts/material-symbols-rounded/MaterialSymbolsRounded.ttf"
python -m json.tool "$ROOT/apps/zed/settings.json" >/dev/null
python -m json.tool "$ROOT/agents/pi/agent/settings.json" >/dev/null
# Pi web research source must ship in repo; ConfigFiles installs every tracked
# extension on fresh machines and config replays.
test -f "$ROOT/agents/pi/agent/extensions/web-research.ts"
node "$ROOT/tests/web-research-auth.mjs"
node "$ROOT/tests/omarchy-plugins.mjs"
grep -q 'name: "web_search"' "$ROOT/agents/pi/agent/extensions/web-research.ts"
grep -q 'for extension in "\$SCRIPT_DIR"/agents/pi/agent/extensions/\*.ts' "$ROOT/scripts/apply/dotfiles.sh"
grep -q 'copy_required "\$extension" "\$HOME/.pi/agent/extensions/\$(basename "\$extension")"' "$ROOT/scripts/apply/dotfiles.sh"
node --input-type=module - "$ROOT/agents/pi/agent/extensions/omarchy-system-theme.ts" <<'JS'
import assert from "node:assert/strict";
import { pathToFileURL } from "node:url";
const { themeMode } = await import(pathToFileURL(process.argv[2]));
assert.equal(themeMode('mode = "light"\nbackground = "#fff"'), "light");
assert.equal(themeMode('mode = "dark"'), "dark");
JS

if [[ -d /usr/share/omarchy/shell/plugins ]]; then
  if ! (cd /usr/share/omarchy/shell/plugins &&
    sha256sum --quiet -c "$ROOT/system/omarchy/plugins/UPSTREAM.sha256"); then
    echo 'Upstream Omarchy sources changed; review clone behavior before updating UPSTREAM.sha256. See system/omarchy/plugins/README.md.' >&2
    exit 1
  fi
fi
if [[ -x /usr/bin/omazed-generator.sh ]]; then
  omazed_tmp="$(mktemp -d)"
  mkdir -p "$omazed_tmp/.local/state/omarchy/current/theme"
  cp "$HOME/.local/state/omarchy/current/theme/colors.toml" "$omazed_tmp/.local/state/omarchy/current/theme/"
  colors="$omazed_tmp/.local/state/omarchy/current/theme/colors.toml"
  sed -i -E 's/^mode[[:space:]]*=.*/mode = "dark"/' "$colors"
  HOME="$omazed_tmp" bash "$ROOT/system/omarchy/hooks/theme-set.d/sync-zed-theme" >/dev/null
  grep -q '"appearance": "dark"' "$omazed_tmp/.config/zed/themes/omazed.json"
  sed -i -E 's/^mode[[:space:]]*=.*/mode = "light"/' "$colors"
  HOME="$omazed_tmp" bash "$ROOT/system/omarchy/hooks/theme-set.d/sync-zed-theme" >/dev/null
  grep -q '"appearance": "light"' "$omazed_tmp/.config/zed/themes/omazed.json"
  python -m json.tool "$omazed_tmp/.config/zed/themes/omazed.json" >/dev/null
  rm -rf "$omazed_tmp"
fi
if command -v qmllint >/dev/null 2>&1; then
  QMLLINT=/usr/lib/qt6/bin/qmllint
  [[ -x $QMLLINT ]] || QMLLINT=$(command -v qmllint)
  # Quickshell supplies qs.* imports at runtime. qmllint needs the matching
  # directory hierarchy; pointing it at shell/ alone cannot resolve qs.Ui.
  mkdir -p "$SMOKE_TMP/imports/qs"
  for module in Commons Ui services; do
    [[ ! -d /usr/share/omarchy/shell/$module ]] ||
      ln -s "/usr/share/omarchy/shell/$module" "$SMOKE_TMP/imports/qs/$module"
  done
  lint_qml() {
    local status=0 warnings
    "$QMLLINT" --import error -I /usr/lib/qt6/qml -I "$SMOKE_TMP/imports" "$@" \
      >"$SMOKE_TMP/qmllint.log" 2>&1 || status=$?
    if (( status != 0 )); then
      cat "$SMOKE_TMP/qmllint.log" >&2
      return "$status"
    fi
    # Dynamic QObject properties and Quickshell type metadata produce many
    # nonfatal warnings. Keep the count; show full diagnostics on request.
    warnings=$(grep -c '^Warning:' "$SMOKE_TMP/qmllint.log" || true)
    printf 'qmllint %s: passed (%s warnings; SMOKE_VERBOSE=1 for details)\n' "${1#"$ROOT/"}" "$warnings"
    if [[ ${SMOKE_VERBOSE:-0} == 1 ]]; then cat "$SMOKE_TMP/qmllint.log"; fi
  }
  lint_qml "$ROOT/system/quickshell/flicko-picker/shell.qml"
  if [[ -d /usr/share/omarchy/shell/Ui ]]; then
    for qml in FrameStyle.qml FrameJoin.qml FrameService.qml; do
      lint_qml "$ROOT/system/omarchy/plugins/andres.desktop-frame/$qml"
    done
    lint_qml "$ROOT/system/omarchy/plugins/andres.pill/Pond.qml" \
      "$ROOT/system/omarchy/plugins/andres.pill/PondSurface.qml" \
      "$ROOT/system/omarchy/plugins/andres.pill/Pill.qml"
    lint_qml "$ROOT/system/omarchy/plugins/andres.workspaces/Pond.qml" \
      "$ROOT/system/omarchy/plugins/andres.workspaces/PondSurface.qml" \
      "$ROOT/system/omarchy/plugins/andres.workspaces/Workspaces.qml"
    lint_qml "$ROOT/system/omarchy/plugins/andres.menu/PondCard.qml" "$ROOT/system/omarchy/plugins/andres.menu/Menu.qml"
    lint_qml "$ROOT/system/omarchy/plugins/andres.notifications/FrameJoin.qml" \
      "$ROOT/system/omarchy/plugins/andres.notifications/PondCard.qml" \
      "$ROOT/system/omarchy/plugins/andres.notifications/DeedButton.qml" \
      "$ROOT/system/omarchy/plugins/andres.notifications/components/RecordingNotificationCard.qml" \
      "$ROOT/system/omarchy/plugins/andres.notifications/Toast.qml" \
      "$ROOT/system/omarchy/plugins/andres.notifications/Service.qml"
    lint_qml "$ROOT/system/omarchy/plugins/andres.tray/FrameJoin.qml" \
      "$ROOT/system/omarchy/plugins/andres.tray/PondCard.qml" \
      "$ROOT/system/omarchy/plugins/andres.tray/FramePanel.qml" \
      "$ROOT/system/omarchy/plugins/andres.tray/Tray.qml"
  else
    echo 'Omarchy plugin lint skipped: installed shell imports unavailable'
  fi
fi
if command -v quickshell >/dev/null 2>&1 && command -v hyprctl >/dev/null 2>&1 && [[ -n ${WAYLAND_DISPLAY:-} ]]; then
  if [[ -d /usr/share/omarchy/shell/Ui ]]; then
    bash "$ROOT/tests/omarchy-qml.sh"
  fi
  FLICKO_PICKER_DIR="$ROOT/system/quickshell/flicko-picker" "$ROOT/bin/flicko-slurp" --self-test >/dev/null
fi

# The gamma keys are silent without an OSD, and Quattro renamed the client the
# old script called (omarchy-swayosd-client -> omarchy-osd).
grep -q 'omarchy-osd ' "$ROOT/bin/hyprsunset-gamma-display"
# The panel slider calls the same script with --no-osd; dropping that flag would
# make every drag frame summon a toast.
grep -q -- '--no-osd' "$ROOT/bin/hyprsunset-gamma-display"
command -v omarchy-osd >/dev/null 2>&1 || echo "warning: omarchy-osd not found in PATH" >&2

# Migrations rewrite ~/.config in place during `omarchy update`. The post-update
# hook only reports that drift; it must never write. Run --check against an empty
# HOME: everything is "missing", and HOME must stay empty afterwards.
hook="$ROOT/system/omarchy/hooks/post-update.d/report-config-drift"
test -x "$hook"
grep -q 'omarchy/hooks/\*\.d' "$ROOT/scripts/apply/dotfiles.sh"
check_home="$(mktemp -d)"
check_out="$(mktemp)"
HOME="$check_home" bash "$ROOT/4 ConfigFiles.sh" --check >"$check_out" 2>&1
test -z "$(ls -A "$check_home")"
grep -q "^== $check_home/.config/fish/config.fish: missing" "$check_out"
grep -q "^== $check_home/.pi/agent/AGENTS.md: missing" "$check_out"
grep -qxF -- '- Never commit code unless asked to.' "$ROOT/agents/pi/agent/AGENTS.md"
grep -q "^== $check_home/.codex/config.toml: missing" "$check_out"
grep -q "^== $check_home/.claude/settings.json: missing" "$check_out"
for agent_instructions in .claude/CLAUDE.md .codex/AGENTS.md .config/opencode/AGENTS.md; do
  grep -qxF "== $check_home/$agent_instructions: missing line: - Never commit code unless asked to." "$check_out"
done
grep -q 'managed target(s) differ from the repo' "$check_out"
rm -rf "$check_home" "$check_out"
# Notifications are stubbed: the hook's job is to shout, and unstubbed it shouts at
# the real desktop on every test run.
notify_stub="$(mktemp -d)"
for cmd in notify-send omarchy-notification-send; do
  printf '#!/bin/sh\nexit 0\n' >"$notify_stub/$cmd"
  chmod +x "$notify_stub/$cmd"
done
# A missing checkout must fail loudly. Exiting 0 here is how a new laptop would go
# unwatched without ever saying so.
! CONFIG_REPO=/nonexistent PATH="$notify_stub:/usr/bin:/bin" \
  bash "$hook" >/dev/null 2>&1
# With a checkout the hook writes only its report, exits 0, and counts headers.
drift_report="$(mktemp -u)"
CONFIG_REPO="$ROOT" CONFIG_DRIFT_REPORT="$drift_report" PATH="$notify_stub:$PATH" \
  bash "$hook" >/dev/null 2>&1
if [[ -f $drift_report ]]; then
  grep -q '^== ' "$drift_report"
fi
rm -rf "$notify_stub" "$drift_report"
# The hook's default path must be the checkout the installer guarantees exists.
grep -q 'CONFIG_REPO:-\$HOME/code/config' "$hook"
grep -q 'CONFIG_REPO="\$HOME/code/config"' "$ROOT/scripts/apply/migrations.sh"
# Config replay owns shell.json, so externally installed widgets must stay in
# that source of truth after their installers run.
grep -q '"id": "loom.recording"' "$ROOT/system/omarchy/shell.json"
grep -q '"id": "andres.linear"' "$ROOT/system/omarchy/shell.json"
# Fresh-laptop tool installs must use each project's unattended curl path.
grep -q 'go.sanetomore.com/commiter' "$ROOT/scripts/install/tools.sh"
grep -q 'SomeoneWithOptions/n8n-cli/main/install.sh' "$ROOT/scripts/install/tools.sh"
grep -q 'SomeoneWithOptions/loom-omarchy-linux/main/install.sh' "$ROOT/scripts/install/tools.sh"
grep -q 'SomeoneWithOptions/linear-omarchy-plugin/main/install.sh' "$ROOT/scripts/install/tools.sh"
grep -q 'bash -s -- --yes' "$ROOT/scripts/install/tools.sh"
# a-front is user-updatable; config replay may seed it, never overwrite it.
grep -q 'a-front" && -d "\$HOME/.pi/agent/skills/a-front" \]\] && continue' "$ROOT/scripts/apply/dotfiles.sh"
# Shared agent skills (if any) are symlinked into pi + Claude Code.
grep -q 'for skill in "\$SCRIPT_DIR"/agents/skills/\*' "$ROOT/scripts/apply/dotfiles.sh"
grep -q 'link_agent_skill "\$skill_name" "\$HOME/.pi/agent/skills"' "$ROOT/scripts/apply/dotfiles.sh"
grep -q 'link_agent_skill "\$skill_name" "\$HOME/.claude/skills"' "$ROOT/scripts/apply/dotfiles.sh"
# Claude skill links must not wait on ~/.claude already existing.
! grep -q '\[\[ -d "\$HOME/.claude" \]\]' "$ROOT/scripts/apply/dotfiles.sh"
[[ -f "$ROOT/agents/codex/config.toml" ]]
grep -q 'copy_required_if_missing "\$SCRIPT_DIR/agents/codex/config.toml"' "$ROOT/scripts/apply/dotfiles.sh"
python -c 'import tomllib, sys; tomllib.load(open(sys.argv[1], "rb"))' "$ROOT/agents/codex/config.toml"
# Claude Code rewrites its own settings.json; config replay seeds it, never clobbers it.
python -m json.tool "$ROOT/agents/claude/settings.json" >/dev/null
grep -q 'copy_required_if_missing "\$SCRIPT_DIR/agents/claude/settings.json"' "$ROOT/scripts/apply/dotfiles.sh"
! grep -q 'copy_required "\$SCRIPT_DIR/agents/claude/settings.json"' "$ROOT/scripts/apply/dotfiles.sh"
grep -q 'arch_install_if_missing "\$package"' "$ROOT/scripts/install/arch.sh"

# Zen: the top-edge hover fix needs both halves, chrome CSS is inert without the pref.
grep -q 'legacyUserProfileCustomizations.stylesheets", true' "$ROOT/apps/zen/user.js"
grep -q '#zen-appcontent-navbar-wrapper' "$ROOT/apps/zen/userChrome.css"

printf 'smoke tests passed\n'
