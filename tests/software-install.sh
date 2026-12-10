#!/usr/bin/env bash
# Hermetic regression test for the software install scripts.
# No installs, sudo, network, package queries, or host updates.
set -euo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)

# `omarchy update` is a manual step: it asks before removing packages, so the
# installer must never invoke it, nor update the system behind its back.
! grep -Eq '(^|[;&|]|\$\()[[:space:]]*([A-Za-z_]+=[^[:space:]]*[[:space:]]+)*omarchy update' \
  "$ROOT/scripts/install/arch.sh"
! grep -q 'OMARCHY_ALLOW_DIRECT_PACMAN' "$ROOT/scripts/install/arch.sh"
! grep -Eq 'pacman[[:space:]]+-S(yu|uy)|pacman[[:space:]]+-Syu' "$ROOT/scripts/install/arch.sh"

# --- App-by-app progress events ---------------------------------------------
# Each block builds a fresh mock environment; every installer is hermetic.

soft_new_env() {
  SOFT=$(mktemp -d)
  mkdir -p "$SOFT/bin" "$SOFT/sysbin" "$SOFT/prefix/bin" "$SOFT/home" "$SOFT/report/actions" "$SOFT/report/stages"
  printf '#!/bin/sh\nexit 0\n' >"$SOFT/prefix/bin/node"
  chmod +x "$SOFT/prefix/bin/node"
  # Isolate PATH from host-installed CLIs in /usr/bin (e.g. gh, opencode, rtk)
  # by exposing only core system utilities in sysbin.
  local util path
  for util in awk base64 basename bash cat chmod cmp cp cut date dirname env \
    false grep gzip head install jq ln ls mkdir mktemp mv openssl printf \
    readlink rm sed sh sort stat tail tar touch tr true wc; do
    path=$(command -v "$util" 2>/dev/null || true)
    [[ -n $path ]] && ln -s "$path" "$SOFT/sysbin/$util"
  done
  : >"$SOFT/calls"
  : >"$SOFT/report/warnings"
  : >"$SOFT/software-events"
  cat >"$SOFT/bin/uname" <<'SH'
#!/bin/sh
if [ "$1" = -m ]; then echo x86_64; exit 0; fi
echo "${SOFT_UNAME:-Linux}"
SH
  cat >"$SOFT/bin/pacman" <<'SH'
#!/bin/bash
printf 'pacman %s\n' "$*" >>"$MOCK_CALLS"
if [ "$1" = -Q ]; then
  case " ${MOCK_INSTALLED:-} " in *" $2 "*) exit 0 ;; esac
  exit 1
fi
if [ "$1" = -Si ]; then
  case " ${MOCK_NOT_IN_REPO:-} " in *" $2 "*) exit 1 ;; esac
  exit 0
fi
exit 99
SH
  cat >"$SOFT/bin/sudo" <<'SH'
#!/bin/bash
printf 'sudo %s\n' "$*" >>"$MOCK_CALLS"
case "$1 $2" in
  'pacman -S')
    case " ${MOCK_FAIL_PACKAGES:-} " in *" ${*: -1} "*) exit 1 ;; esac
    ;;
esac
exit 0
SH
  cat >"$SOFT/bin/omarchy" <<'SH'
#!/bin/bash
printf 'omarchy %s\n' "$*" >>"$MOCK_CALLS"
state="$SOFT_STATE_DIR/editor"
if [ "$1 $2" = 'default editor' ]; then
  if [ -n "${3:-}" ]; then printf '%s\n' "$3" >"$state"; fi
  cat "$state" 2>/dev/null
  exit 0
fi
if [ "$1" = update ]; then
  printf 'unexpected omarchy update: %s\n' "$*" >&2
  exit 99
fi
if [ "$1 $2" = 'pkg add' ]; then
  case " ${MOCK_FAIL_PKG_ADD:-} " in *" $3 "*) exit 1 ;; esac
fi
exit 0
SH
  for tool in mise omarchy-webapp-install systemctl pi clasp vercel rtk brew yay superwhisper; do
    printf '#!/bin/sh\nprintf "%s %%s\\n" "%s" "$*" >>"$MOCK_CALLS"\nexit 0\n' "$tool" "$tool" >"$SOFT/bin/$tool"
  done
  # Mirrors the real helper: writes a mise-backed wrapper into ~/.local/bin, so
  # a second run of the installer sees the command and reports it as present.
  cat >"$SOFT/bin/omarchy-mise-install" <<'SH'
#!/bin/bash
printf 'omarchy-mise-install %s\n' "$*" >>"$MOCK_CALLS"
command=${2:-$1}
mkdir -p "$HOME/.local/bin"
printf '#!/bin/sh\nexit 0\n' >"$HOME/.local/bin/$command"
chmod +x "$HOME/.local/bin/$command"
exit "${MOCK_MISE_INSTALL_STATUS:-0}"
SH
  cat >"$SOFT/bin/turso" <<'SH'
#!/bin/sh
printf 'turso %s\n' "$*" >>"$MOCK_CALLS"
[ "$1" = whoami ] && exit "${MOCK_TURSO_STATUS:-0}"
exit 0
SH
  cat >"$SOFT/bin/brew" <<'SH'
#!/bin/bash
printf 'brew %s\n' "$*" >>"$MOCK_CALLS"
case "$1 $2" in
  'list --formula'|'list --cask')
    case " ${MOCK_INSTALLED:-} " in *" $3 "*) exit 0 ;; esac
    exit 1
    ;;
esac
case "$1" in
  '--prefix') echo "${MOCK_CALLS%/calls}/prefix" ;;
esac
exit 0
SH
  cat >"$SOFT/bin/yay" <<'SH'
#!/bin/sh
printf 'yay %s\n' "$*" >>"$MOCK_CALLS"
exit "${MOCK_YAY_STATUS:-0}"
SH
  cat >"$SOFT/bin/tailscale" <<'SH'
#!/bin/sh
printf 'tailscale %s\n' "$*" >>"$MOCK_CALLS"
[ "$1" = status ] && exit "${MOCK_TAILSCALE_STATUS:-1}"
exit 0
SH
  # The Slack CLI release is a tarball piped into tar, so serve a stub one.
  mkdir -p "$SOFT/slack-release/bin"
  printf '#!/bin/sh\nexit 0\n' >"$SOFT/slack-release/bin/slack"
  chmod +x "$SOFT/slack-release/bin/slack"
  tar -czf "$SOFT/slack-release.tar.gz" -C "$SOFT/slack-release" bin
  # T3 Code: a nightly release listing, its updater manifest and a stub AppImage
  # whose sha512 the manifest carries (MOCK_T3_SHA512 overrides it).
  mkdir -p "$SOFT/t3"
  printf '#!/bin/sh\nexit 1\n' >"$SOFT/t3/T3-Code-Nightly-x86_64.AppImage"
  printf '[{"tag_name":"v0.1.15","prerelease":false,"draft":false,"assets":[{"name":"T3-Code-x86_64.AppImage"}]},{"tag_name":"v9.9.9-nightly.1","prerelease":true,"draft":false,"assets":[{"name":"T3-Code-Nightly-x86_64.AppImage"}]}]\n' \
    >"$SOFT/t3/releases.json"
  printf 'version: 9.9.9-nightly.1\nfiles:\n  - url: T3-Code-Nightly-x86_64.AppImage\n    sha512: %s\n    size: 1\n' \
    "$(openssl dgst -sha512 -binary "$SOFT/t3/T3-Code-Nightly-x86_64.AppImage" | base64 -w0)" \
    >"$SOFT/t3/nightly-linux.yml"
  cat >"$SOFT/bin/curl" <<'SH'
#!/bin/sh
printf 'curl %s\n' "$*" >>"$MOCK_CALLS"
[ "${MOCK_CURL_STATUS:-0}" = 0 ] || exit "$MOCK_CURL_STATUS"
case "$*" in
  *slack_cli_*) cat "$SOFT_STATE_DIR/slack-release.tar.gz" ;;
  *api.github.com/repos/pingdotgg/t3code/releases*) cat "$SOFT_STATE_DIR/t3/releases.json" ;;
  */nightly-linux.yml)
    if [ -n "${MOCK_T3_SHA512:-}" ]; then
      sed "s|sha512: .*|sha512: $MOCK_T3_SHA512|" "$SOFT_STATE_DIR/t3/nightly-linux.yml"
    else
      cat "$SOFT_STATE_DIR/t3/nightly-linux.yml"
    fi ;;
  */T3-Code-Nightly-x86_64.AppImage) cat "$SOFT_STATE_DIR/t3/T3-Code-Nightly-x86_64.AppImage" ;;
esac
exit 0
SH
  # A global npm install puts the package's command on PATH, as on macOS.
  cat >"$SOFT/bin/npm" <<'SH'
#!/bin/sh
printf 'npm %s\n' "$*" >>"$MOCK_CALLS"
[ "${MOCK_NPM_STATUS:-0}" = 0 ] || exit "$MOCK_NPM_STATUS"
if [ "$1 $2 $3" = 'install --global @playwright/cli' ]; then
  printf '#!/bin/sh\nprintf "playwright-cli %%s\\n" "$*" >>"$MOCK_CALLS"\n' >"${MOCK_CALLS%/calls}/bin/playwright-cli"
  chmod +x "${MOCK_CALLS%/calls}/bin/playwright-cli"
fi
exit 0
SH
  printf '#!/bin/sh\nexit 1\n' >"$SOFT/bin/omarchy-hw-vulkan"
  chmod +x "$SOFT/bin/"*
}

soft_run() {
  status=0
  env CONFIG_ZEN_MEDIA=0 HOME="$SOFT/home" PATH="$SOFT/bin:$SOFT/sysbin" MOCK_CALLS="$SOFT/calls" \
    SOFT_STATE_DIR="$SOFT" BOOTSTRAP_REPORT_DIR="$SOFT/report" BOOTSTRAP_STAGE=software \
    BOOTSTRAP_SOFTWARE_PROGRESS_FILE="$SOFT/software-events" \
    bash "$ROOT/1 SoftwareInstall.sh" >"$SOFT/output" 2>&1 || status=$?
}

soft_assert_no_done_after_fail() {
  # Within one operation, a fail record must never be followed by done.
  python3 - "$SOFT/software-events" <<'PY'
import sys
ops = {}
for line in open(sys.argv[1]):
    state, _, label = line.rstrip("\n").partition("\t")
    ops.setdefault(label, []).append(state)
for label, states in ops.items():
    assert "fail" not in states or "done" not in states, (label, states)
PY
}

# set -e exempts negated commands, so absence is asserted explicitly.
soft_assert_absent() {
  local pattern=$1 file=$2
  if grep -q -- "$pattern" "$file" 2>/dev/null; then
    printf 'unexpected %s in %s\n' "$pattern" "$file" >&2
    exit 1
  fi
}

# Omarchy: everything mocked green. Events must track the real operation
# order: removal first, then per-package installs.
soft_new_env
MOCK_INSTALLED='zed omazed 1password 1password-cli'
# turso-cli-bin only exists in the AUR, so it must take the yay path.
MOCK_NOT_IN_REPO='turso-cli-bin'
export MOCK_INSTALLED MOCK_NOT_IN_REPO
status=0
soft_run
[[ $status == 0 ]]
[[ ! -s "$SOFT/report/warnings" ]]
[[ $(head -n1 "$SOFT/software-events") == $'start\tRemoving stock Omarchy apps…' ]]
soft_assert_absent 'Updating Omarchy and system packages' "$SOFT/software-events"
soft_assert_absent '^omarchy update' "$SOFT/calls"
grep -q 'Omarchy update → run it yourself' "$SOFT/report/actions/system-update"
grep -q 'Run: omarchy update' "$SOFT/report/actions/system-update"
grep -q $'done\tStock Omarchy apps removed' "$SOFT/software-events"
grep -q $'start\tInstalling fish…' "$SOFT/software-events"
grep -q $'done\tfish installed' "$SOFT/software-events"
grep -q $'start\tInstalling Node.js…' "$SOFT/software-events"
grep -q $'done\tNode.js installed' "$SOFT/software-events"
grep -q $'start\tInstalling Go…' "$SOFT/software-events"
grep -q $'done\tGo installed' "$SOFT/software-events"
grep -q $'skip\tZed already installed' "$SOFT/software-events"
grep -q $'start\tInstalling Zen browser…' "$SOFT/software-events"
grep -q $'done\tZen browser installed' "$SOFT/software-events"
grep -q $'start\tInstalling Tailscale…' "$SOFT/software-events"
grep -q $'done\tTailscale installed' "$SOFT/software-events"
grep -q $'start\tConfiguring Tailscale…' "$SOFT/software-events"
grep -q $'done\tTailscale configured' "$SOFT/software-events"
grep -q $'start\tConfiguring 1Password…' "$SOFT/software-events"
grep -q $'done\t1Password configured' "$SOFT/software-events"
grep -q $'skip\tpi already installed' "$SOFT/software-events"
grep -q $'done\tgh installed' "$SOFT/software-events"
grep -q $'done\tClaude Code installed' "$SOFT/software-events"
grep -q $'done\tCodex installed' "$SOFT/software-events"
grep -q $'done\topencode installed' "$SOFT/software-events"
grep -q '^npm install --global @openai/codex$' "$SOFT/calls"
grep -q '^sudo pacman -S --needed --noconfirm opencode$' "$SOFT/calls"
grep -q '^omarchy-mise-install gh gh$' "$SOFT/calls"
grep -q '^omarchy-mise-install claude claude$' "$SOFT/calls"
grep -q $'done\tcommiter installed' "$SOFT/software-events"
grep -q $'done\tn8n-cli installed' "$SOFT/software-events"
grep -q '^curl -fsSL https://raw.githubusercontent.com/SomeoneWithOptions/n8n-cli/main/install.sh$' "$SOFT/calls"
grep -q $'done\tclasp installed' "$SOFT/software-events"
grep -q '^mise config set --global tools."npm:vercel".version latest$' "$SOFT/calls"
grep -q '^mise config set --global --append tools."npm:vercel".trust_policy_excludes vercel@>=58.5.1$' "$SOFT/calls"
grep -q '^mise config set --global --append tools."npm:vercel".trust_policy_excludes @vercel/\*$' "$SOFT/calls"
grep -q $'done\tloom-omarchy-linux installed' "$SOFT/software-events"
grep -q $'done\tlinear-omarchy-plugin installed' "$SOFT/software-events"
grep -q $'done\tturso-cli-bin installed' "$SOFT/software-events"
! grep -q $'fail' "$SOFT/software-events"
grep -q '^sudo pacman -S --needed --noconfirm fish$' "$SOFT/calls"
grep -q '^yay -S --needed --noconfirm turso-cli-bin$' "$SOFT/calls"
# Slack CLI: the Linux release tarball, linked as slack-cli beside the desktop app.
grep -q $'done\tSlack CLI installed' "$SOFT/software-events"
grep -q '^curl -fsSL https://github.com/slackapi/slack-cli/releases/latest/download/slack_cli_latest_linux_amd64.tar.gz$' "$SOFT/calls"
[[ -x "$SOFT/home/.slack/bin/slack" ]]
[[ $(readlink "$SOFT/home/.local/bin/slack-cli") == "$SOFT/home/.slack/bin/slack" ]]
# Playwright: Omarchy mise wrappers, then the agent skill linked like the repo's own.
grep -q '^omarchy-mise-install npm:playwright playwright$' "$SOFT/calls"
grep -q '^omarchy-mise-install npm:@playwright/cli playwright-cli$' "$SOFT/calls"
grep -q $'done\tplaywright-cli skill installed' "$SOFT/software-events"
[[ $(readlink "$SOFT/home/.claude/skills/playwright-cli") == ../../.agents/skills/playwright-cli ]]
[[ $(readlink "$SOFT/home/.pi/agent/skills/playwright-cli") == ../../../.agents/skills/playwright-cli ]]
# T3 Code: newest nightly (not the stable release), checksum-verified, plus a
# menu entry that goes through the 1Password key launcher.
grep -q $'done\tT3 Code installed' "$SOFT/software-events"
grep -q '^curl -fsSL https://github.com/pingdotgg/t3code/releases/download/v9.9.9-nightly.1/nightly-linux.yml$' "$SOFT/calls"
grep -q '^curl -fsSL https://github.com/pingdotgg/t3code/releases/download/v9.9.9-nightly.1/T3-Code-Nightly-x86_64.AppImage$' "$SOFT/calls"
cmp -s "$SOFT/t3/T3-Code-Nightly-x86_64.AppImage" "$SOFT/home/Applications/T3-Code.AppImage"
[[ -x "$SOFT/home/Applications/T3-Code.AppImage" ]]
grep -qx "Exec=$SOFT/home/.local/bin/t3code-launch %U" "$SOFT/home/.local/share/applications/t3code.desktop"
rm -rf "$SOFT"
unset MOCK_INSTALLED MOCK_NOT_IN_REPO

# T3 Code: a checksum mismatch installs nothing and reports failure.
soft_new_env
MOCK_T3_SHA512=bogus
export MOCK_T3_SHA512
soft_run
[[ $status == 0 ]]
grep -q $'fail\tT3 Code installation failed' "$SOFT/software-events"
grep -q 'T3 Code nightly AppImage download failed.' "$SOFT/report/warnings"
grep -q 'T3 Code AppImage checksum mismatch' "$SOFT/output"
[[ ! -e "$SOFT/home/Applications/T3-Code.AppImage" ]]
[[ ! -e "$SOFT/home/.local/share/applications/t3code.desktop" ]]
soft_assert_no_done_after_fail
rm -rf "$SOFT"
unset MOCK_T3_SHA512

# Omarchy: everything already installed reports skip where detection exists
# and runs no package installers.
soft_new_env
MOCK_INSTALLED='fish ghostty vim terraform aws-cli-v2 google-cloud-cli bind fwupd cmatrix vlc gsfonts ttf-liberation libfprint fprintd usbutils libcamera libcamera-ipa libcamera-tools pipewire-libcamera gst-plugin-libcamera v4l2loopback-dkms zed omazed zen-browser-bin tailscale 1password 1password-cli turso-cli-bin'
# turso whoami fails, so the sign-in follow-up note must be written.
MOCK_TURSO_STATUS=1
export MOCK_INSTALLED MOCK_TURSO_STATUS
printf '#!/bin/sh\nexit 0\n' >"$SOFT/bin/loom"
for present in gh claude codex opencode; do
  printf '#!/bin/sh\nexit 0\n' >"$SOFT/bin/$present"
  chmod +x "$SOFT/bin/$present"
done
chmod +x "$SOFT/bin/loom"
mkdir -p "$SOFT/home/.local/bin"
touch "$SOFT/home/.local/bin/c"
chmod +x "$SOFT/home/.local/bin/c"
mkdir -p "$SOFT/home/Applications"
printf '#!/bin/sh\nexit 1\n' >"$SOFT/home/Applications/T3-Code.AppImage"
chmod +x "$SOFT/home/Applications/T3-Code.AppImage"
mkdir -p "$SOFT/home/.slack/bin"
printf '#!/bin/sh\nexit 0\n' >"$SOFT/home/.slack/bin/slack"
chmod +x "$SOFT/home/.slack/bin/slack"
# A skill entry the user made by hand is never replaced.
mkdir -p "$SOFT/home/.claude/skills/playwright-cli"
# Signed out: `auth status --check` fails, so the login note must be written.
cat >"$SOFT/home/.local/bin/n8n" <<'SH'
#!/bin/sh
printf 'n8n %s\n' "$*" >>"$MOCK_CALLS"
exit 1
SH
chmod +x "$SOFT/home/.local/bin/n8n"
mkdir -p "$SOFT/home/.config/omarchy/plugins/andres.linear/bin"
printf '{}' >"$SOFT/home/.config/omarchy/plugins/andres.linear/manifest.json"
printf '#!/bin/sh\nexit 99\n' >"$SOFT/home/.config/omarchy/plugins/andres.linear/bin/omarchy-linear-setup"
chmod +x "$SOFT/home/.config/omarchy/plugins/andres.linear/bin/omarchy-linear-setup"
soft_run
[[ $status == 0 ]]
grep -q $'skip\tfish already installed' "$SOFT/software-events"
grep -q $'skip\tZed already installed' "$SOFT/software-events"
grep -q $'start\tConfiguring Zen browser…' "$SOFT/software-events"
grep -q $'done\tZen browser configured' "$SOFT/software-events"
grep -q $'skip\tTailscale already installed' "$SOFT/software-events"
grep -q $'start\tConfiguring 1Password…' "$SOFT/software-events"
grep -q $'done\t1Password configured' "$SOFT/software-events"
grep -q $'skip\trtk already installed' "$SOFT/software-events"
grep -q $'skip\tpi already installed' "$SOFT/software-events"
grep -q $'skip\tgh already installed' "$SOFT/software-events"
grep -q $'skip\tClaude Code already installed' "$SOFT/software-events"
grep -q $'skip\tCodex already installed' "$SOFT/software-events"
grep -q $'skip\tOpenCode already installed' "$SOFT/software-events"
soft_assert_absent '^npm install --global @openai/codex$' "$SOFT/calls"
soft_assert_absent '^sudo pacman -S --needed --noconfirm opencode$' "$SOFT/calls"
soft_assert_absent '^omarchy-mise-install gh' "$SOFT/calls"
soft_assert_absent '^omarchy-mise-install claude' "$SOFT/calls"
grep -q $'skip\tcommiter already installed' "$SOFT/software-events"
grep -q $'skip\tn8n-cli already installed' "$SOFT/software-events"
soft_assert_absent 'n8n-cli/main/install.sh' "$SOFT/calls"
grep -q '^n8n auth status --check$' "$SOFT/calls"
grep -q 'n8n CLI → sign in' "$SOFT/report/actions/n8n"
grep -q 'Run: n8n auth login' "$SOFT/report/actions/n8n"
grep -q $'done\tclasp installed' "$SOFT/software-events"
grep -q $'skip\tloom-omarchy-linux already installed' "$SOFT/software-events"
grep -q $'skip\tlinear-omarchy-plugin already installed' "$SOFT/software-events"
grep -q $'skip\tturso-cli-bin already installed' "$SOFT/software-events"
grep -q $'skip\tSlack CLI already installed' "$SOFT/software-events"
soft_assert_absent 'slack_cli_' "$SOFT/calls"
[[ -L "$SOFT/home/.local/bin/slack-cli" ]]
grep -q $'skip\tT3 Code already installed' "$SOFT/software-events"
soft_assert_absent 'pingdotgg/t3code' "$SOFT/calls"
[[ -d "$SOFT/home/.claude/skills/playwright-cli" && ! -L "$SOFT/home/.claude/skills/playwright-cli" ]]
grep -q 'Turso CLI → sign in' "$SOFT/report/actions/turso"
grep -q 'Run: turso auth login' "$SOFT/report/actions/turso"
grep -q $'start\tConfiguring Tailscale…' "$SOFT/software-events"
grep -q $'done\tTailscale configured' "$SOFT/software-events"
! grep -q '^sudo pacman -S ' "$SOFT/calls"
! grep -q '^pacman -Si ' "$SOFT/calls"
rm -rf "$SOFT"
unset MOCK_INSTALLED MOCK_TURSO_STATUS

# Omarchy: a failing optional package warns and reports failure, later packages
# continue, and no success is ever claimed for the failed operation.
soft_new_env
MOCK_FAIL_PACKAGES='fish opencode'
MOCK_NOT_IN_REPO='libfprint turso-cli-bin'
MOCK_YAY_STATUS=1
export MOCK_FAIL_PACKAGES MOCK_NOT_IN_REPO MOCK_YAY_STATUS
soft_run
[[ $status == 0 ]]
grep -q $'fail\tfish installation failed' "$SOFT/software-events"
! grep -q $'done\tfish installed' "$SOFT/software-events"
grep -q $'fail\topencode installation failed' "$SOFT/software-events"
! grep -q $'done\topencode installed' "$SOFT/software-events"
grep -q $'fail\tlibfprint installation failed' "$SOFT/software-events"
grep -q $'done\tvim installed' "$SOFT/software-events"
grep -q 'pacman install fish failed.' "$SOFT/report/warnings"
grep -q 'yay install libfprint failed.' "$SOFT/report/warnings"
grep -q $'fail\tturso-cli-bin installation failed' "$SOFT/software-events"
grep -q 'yay install turso-cli-bin failed.' "$SOFT/report/warnings"
soft_assert_no_done_after_fail
rm -rf "$SOFT"
unset MOCK_FAIL_PACKAGES MOCK_NOT_IN_REPO MOCK_YAY_STATUS

# Omarchy: a failed Tailscale package install must skip all Tailscale
# configuration (no service/webapp/tailscale calls) while later optional work
# continues, because progress_step reports the command failure explicitly.
soft_new_env
MOCK_FAIL_PKG_ADD=tailscale
export MOCK_FAIL_PKG_ADD
soft_run
[[ $status == 0 ]]
grep -q $'start\tInstalling Tailscale…' "$SOFT/software-events"
grep -q $'fail\tTailscale installation failed' "$SOFT/software-events"
soft_assert_absent 'Configuring Tailscale' "$SOFT/software-events"
soft_assert_absent $'done\tTailscale' "$SOFT/software-events"
soft_assert_absent '^systemctl .*omarchy-tailscale-receive' "$SOFT/calls"
soft_assert_absent '^sudo tailscale ' "$SOFT/calls"
soft_assert_absent '^tailscale ' "$SOFT/calls"
soft_assert_absent 'omarchy-webapp-install' "$SOFT/calls"
grep -q $'done\t1Password installed' "$SOFT/software-events"
grep -q $'done\tcommiter installed' "$SOFT/software-events"
grep -q 'omarchy install tailscale package failed.' "$SOFT/report/warnings"
soft_assert_no_done_after_fail
rm -rf "$SOFT"
unset MOCK_FAIL_PKG_ADD

# Omarchy: a package missing from the repos with no yay warns and reports
# failure. PATH excludes /usr/bin so the real yay binary is never consulted.
soft_new_env
MOCK_NOT_IN_REPO='libfprint'
export MOCK_NOT_IN_REPO
mkdir -p "$SOFT/core"
ln -s /usr/bin/date "$SOFT/core/date"
ln -s /usr/bin/tee "$SOFT/core/tee"
ln -s /usr/bin/bash "$SOFT/core/bash"
ln -s /usr/bin/dirname "$SOFT/core/dirname"
ln -s /usr/bin/chmod "$SOFT/core/chmod"
rm "$SOFT/bin/yay"
status=0
env CONFIG_ZEN_MEDIA=0 HOME="$SOFT/home" PATH="$SOFT/bin:$SOFT/core" MOCK_CALLS="$SOFT/calls" \
  SOFT_STATE_DIR="$SOFT" BOOTSTRAP_REPORT_DIR="$SOFT/report" BOOTSTRAP_STAGE=software \
  BOOTSTRAP_SOFTWARE_PROGRESS_FILE="$SOFT/software-events" \
  bash "$ROOT/1 SoftwareInstall.sh" >"$SOFT/output" 2>&1 || status=$?
[[ $status == 0 ]]
grep -q 'Cannot install libfprint: package unavailable and yay not found.' "$SOFT/output"
grep -q $'fail\tlibfprint installation failed' "$SOFT/software-events"
grep -q $'done\tvim installed' "$SOFT/software-events"
rm -rf "$SOFT"
unset MOCK_NOT_IN_REPO

# Shell-pipeline installer: a failed curl must fail the pipeline under
# pipefail, emit a fail record, and never a done record for that operation.
soft_new_env
MOCK_CURL_STATUS=1
export MOCK_CURL_STATUS
soft_run
[[ $status == 0 ]]
grep -q $'fail\tcommiter installation failed' "$SOFT/software-events"
! grep -q $'done\tcommiter installed' "$SOFT/software-events"
grep -q 'commiter installer failed.' "$SOFT/report/warnings"
grep -q $'fail\tn8n-cli installation failed' "$SOFT/software-events"
! grep -q $'done\tn8n-cli installed' "$SOFT/software-events"
grep -q 'n8n-cli installer failed.' "$SOFT/report/warnings"
[[ ! -e "$SOFT/report/actions/n8n" ]]
grep -q $'fail\tSlack CLI installation failed' "$SOFT/software-events"
grep -q 'Slack CLI download failed.' "$SOFT/report/warnings"
[[ ! -e "$SOFT/home/.local/bin/slack-cli" ]]
grep -q $'done\tclasp installed' "$SOFT/software-events"
soft_assert_no_done_after_fail
rm -rf "$SOFT"
unset MOCK_CURL_STATUS

# macOS: Homebrew formulas and casks with friendly app names.
soft_new_env
SOFT_UNAME=Darwin
export SOFT_UNAME
MOCK_INSTALLED='git gh fish vim mise ghostty'
export MOCK_INSTALLED
soft_run
[[ $status == 0 ]]
grep -q $'skip\tHomebrew already installed' "$SOFT/software-events"
grep -q $'start\tUpdating Homebrew…' "$SOFT/software-events"
grep -q $'done\tHomebrew updated' "$SOFT/software-events"
grep -q $'skip\tgit already installed' "$SOFT/software-events"
grep -q $'done\t1password-cli installed' "$SOFT/software-events"
grep -q $'done\tNode.js 24 configured' "$SOFT/software-events"
grep -q $'done\tGo installed' "$SOFT/software-events"
grep -q $'start\tInstalling Zed…' "$SOFT/software-events"
grep -q $'done\tZed installed' "$SOFT/software-events"
grep -q $'done\t1Password installed' "$SOFT/software-events"
grep -q $'done\tcommiter installed' "$SOFT/software-events"
grep -q $'done\tn8n-cli installed' "$SOFT/software-events"
grep -q $'skip\tpi already installed' "$SOFT/software-events"
grep -q $'skip\tgh already installed' "$SOFT/software-events"
grep -q $'done\tClaude Code installed' "$SOFT/software-events"
grep -q $'done\tCodex installed' "$SOFT/software-events"
grep -q $'done\tOpenCode installed' "$SOFT/software-events"
grep -q '^npm install --global @openai/codex$' "$SOFT/calls"
grep -q '^brew install anomalyco/tap/opencode$' "$SOFT/calls"
# The Omarchy wrapper is never used off Omarchy, even when it is on PATH.
soft_assert_absent '^omarchy-mise-install claude' "$SOFT/calls"
grep -q $'skip\tclasp already installed' "$SOFT/software-events"
grep -q '^brew install tursodatabase/tap/turso$' "$SOFT/calls"
grep -q $'done\tturso installed' "$SOFT/software-events"
for package in awscli btop eza fd fzf ripgrep zoxide; do
  grep -q "^brew install ${package}\$" "$SOFT/calls"
done
grep -q '^brew install hashicorp/tap/terraform$' "$SOFT/calls"
grep -q $'done\tterraform installed' "$SOFT/software-events"
grep -q '^brew install --cask google-chrome$' "$SOFT/calls"
grep -q $'done\tGoogle Chrome installed' "$SOFT/software-events"
grep -q '^brew install --cask docker-desktop$' "$SOFT/calls"
grep -q $'done\tDocker Desktop installed' "$SOFT/software-events"
grep -q '^brew install --cask slack-cli$' "$SOFT/calls"
grep -q $'done\tSlack CLI installed' "$SOFT/software-events"
grep -q '^brew install --cask t3-code@nightly$' "$SOFT/calls"
grep -q $'done\tT3 Code installed' "$SOFT/software-events"
soft_assert_absent 'slack_cli_' "$SOFT/calls"
grep -q '^npm install --global playwright$' "$SOFT/calls"
grep -q '^npm install --global @playwright/cli$' "$SOFT/calls"
grep -q '^playwright-cli install --skills=agents --global$' "$SOFT/calls"
! grep -q $'fail' "$SOFT/software-events"
rm -rf "$SOFT"
unset MOCK_INSTALLED SOFT_UNAME

# macOS: a failed Homebrew installer reports failure and never success. curl
# emits a failing script because the installer runs inside command substitution.
soft_new_env
rm "$SOFT/bin/brew"
SOFT_UNAME=Darwin
export SOFT_UNAME
cat >"$SOFT/bin/curl" <<'SH'
#!/bin/sh
printf 'curl %s\n' "$*" >>"$MOCK_CALLS"
printf 'exit 9\n'
SH
chmod +x "$SOFT/bin/curl"
soft_run
[[ $status == 0 ]]
grep -q $'fail\tHomebrew installation failed' "$SOFT/software-events"
! grep -q $'done\tHomebrew' "$SOFT/software-events"
grep -q 'Homebrew installer failed.' "$SOFT/report/warnings"
! grep -q '^brew ' "$SOFT/calls"
rm -rf "$SOFT"
unset SOFT_UNAME

# macOS: a hermetic Homebrew installer success path. The mocked curl output
# (run by /bin/bash -c) drops a stub brew onto the test PATH, so no host
# installation happens and the done event must be emitted after brew verifies.
soft_new_env
rm "$SOFT/bin/brew"
SOFT_UNAME=Darwin
export SOFT_UNAME
cat >"$SOFT/bin/brew-template" <<'SH'
#!/bin/bash
printf 'brew %s\n' "$*" >>"$MOCK_CALLS"
case "$1 $2" in
  'list --formula'|'list --cask')
    case " ${MOCK_INSTALLED:-} " in *" $3 "*) exit 0 ;; esac
    exit 1
    ;;
esac
case "$1" in
  '--prefix') echo "${MOCK_CALLS%/calls}/prefix" ;;
esac
exit 0
SH
cat >"$SOFT/bin/curl" <<SH
#!/bin/sh
printf 'curl %s\n' "\$*" >>"\$MOCK_CALLS"
cp "$SOFT/bin/brew-template" "$SOFT/bin/brew"
exit 0
SH
chmod +x "$SOFT/bin/curl" "$SOFT/bin/brew-template"
soft_run
[[ $status == 0 ]]
grep -q $'start\tInstalling Homebrew…' "$SOFT/software-events"
grep -q $'done\tHomebrew installed' "$SOFT/software-events"
! grep -q $'skip\tHomebrew already installed' "$SOFT/software-events"
! grep -q $'fail\tHomebrew' "$SOFT/software-events"
grep -q '^curl ' "$SOFT/calls"
grep -q '^brew update$' "$SOFT/calls"
grep -q $'start\tUpdating Homebrew…' "$SOFT/software-events"
rm -rf "$SOFT"
unset SOFT_UNAME

# report_software_progress: validation, TSV records, readable stdout.
HELPER=$(mktemp -d)
: >"$HELPER/events"
printf '#!/bin/bash\n. "$1/scripts/lib/report.sh"\nreport_software_progress "$2" "$3"\n' >"$HELPER/probe.sh"
chmod +x "$HELPER/probe.sh"
probe_progress() {
  local status=0
  env -u BOOTSTRAP_SOFTWARE_PROGRESS_FILE bash "$HELPER/probe.sh" "$ROOT" "$1" "$2" \
    >"$HELPER/out" 2>&1 || status=$?
  printf '%s' "$status"
}
[[ $(probe_progress start 'Installing Zen browser…') == 0 ]]
grep -q '→ Installing Zen browser…' "$HELPER/out"
[[ $(probe_progress done 'Zen browser installed') == 0 ]]
grep -q '✓ Zen browser installed' "$HELPER/out"
[[ $(probe_progress skip 'Zed already installed') == 0 ]]
grep -q '– Zed already installed' "$HELPER/out"
[[ $(probe_progress fail 'Zen browser installation failed') == 0 ]]
grep -q '! Zen browser installation failed' "$HELPER/out"
[[ $(probe_progress bogus 'Zen browser installation failed') == 2 ]]
grep -q 'invalid state: bogus' "$HELPER/out"
[[ $(probe_progress start '') == 2 ]]
[[ $(probe_progress start $'zen\tbad') == 2 ]]
grep -q 'without tabs or newlines' "$HELPER/out"
[[ $(probe_progress start $'zen\nbad') == 2 ]]
(
  export BOOTSTRAP_SOFTWARE_PROGRESS_FILE="$HELPER/events"
  . "$ROOT/scripts/lib/report.sh"
  report_software_progress start 'Installing Zen browser…'
  report_software_progress done 'Zen browser installed'
) >/dev/null
printf 'start\tInstalling Zen browser…\ndone\tZen browser installed\n' >"$HELPER/expected"
cmp "$HELPER/events" "$HELPER/expected"
: >"$HELPER/events"
env BOOTSTRAP_SOFTWARE_PROGRESS_FILE="$HELPER/events" bash "$HELPER/probe.sh" "$ROOT" bogus x \
  >/dev/null 2>&1 || true
[[ ! -s "$HELPER/events" ]]
rm -rf "$HELPER"

printf 'software install tests passed\n'
