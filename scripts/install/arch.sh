# Arch/Omarchy package and service install.

# `omarchy default editor` ends in a desktop notification and returns the toast's
# exit status. Right after an `omarchy update` restarts the shell, the notification
# daemon is not back on the bus yet, so the call reports failure even though the
# editor was written. Verify the setting instead of trusting the exit code.
set_default_editor() {
  local editor="$1"

  omarchy default editor "$editor" >/dev/null 2>&1
  [ "$(omarchy default editor 2>/dev/null)" = "$editor" ] && return 0

  warn "set ${editor} as default editor failed."
  return 1
}

remove_stock_omarchy_apps() {
  local failures=0

  log "Removing stock Omarchy apps not wanted on this laptop config."
  report_software_progress start 'Removing stock Omarchy apps…'

  # omarchy-launch-editor otherwise falls back to nvim after it is removed.
  set_default_editor vim || failures=$((failures + 1))
  run_or_warn "remove unwanted Omarchy packages" omarchy pkg drop \
    omarchy-nvim neovim \
    obsidian xournalpp aether cliamp kdenlive pinta || failures=$((failures + 1))

  # A warned substep must not report whole-operation success.
  if [ "$failures" -eq 0 ]; then
    report_software_progress done 'Stock Omarchy apps removed'
  else
    report_software_progress fail 'Stock Omarchy apps removal failed'
  fi
}

# `omarchy install service tailscale` ends in a bare `tailscale up`, which blocks
# the whole install until the device is authenticated in a browser. Every other
# step of that installer is unattended, so run those here and leave the login for
# later -- or pass TS_AUTHKEY to finish it now.
install_arch_tailscale() {
  local failures=0
  local logged_in=0

  if pacman_package_installed tailscale; then
    log "tailscale is already installed."
    report_software_progress skip 'Tailscale already installed'
  elif ! progress_step 'Installing Tailscale…' 'Tailscale installed' \
      'Tailscale installation failed' \
      "omarchy install tailscale package" omarchy pkg add tailscale; then
    return 0
  fi

  report_software_progress start 'Configuring Tailscale…'
  run_or_warn "enable tailscaled" sudo systemctl enable --now tailscaled.service \
    || failures=$((failures + 1))
  # A prefs edit: works while logged out and survives a later `tailscale up`.
  run_or_warn "allow ${USER} to manage Tailscale" sudo tailscale set --operator="$USER" \
    || failures=$((failures + 1))
  run_or_warn "enable Taildrop receive unit" \
    systemctl --user enable omarchy-tailscale-receive.service || failures=$((failures + 1))
  run_or_warn "install Tailscale web app" omarchy-webapp-install "Tailscale" \
    "https://login.tailscale.com/admin/machines" \
    https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/tailscale-light.png \
    || failures=$((failures + 1))
  # No `omarchy-plugin-enable omarchy.tailscale`: the bar runs this repo's own
  # andres.tailscale clone, wired up by omarchy/shell.json.

  # `tailscale status` exits non-zero while logged out or while tailscaled is down.
  if tailscale status >/dev/null 2>&1; then
    logged_in=1
    log "Tailscale is already logged in."
    run_or_warn "start Taildrop receive" \
      systemctl --user start omarchy-tailscale-receive.service || failures=$((failures + 1))
  elif [ -n "${TS_AUTHKEY:-}" ]; then
    run_or_warn "tailscale up with TS_AUTHKEY" \
      sudo tailscale up --accept-routes --auth-key "$TS_AUTHKEY" || failures=$((failures + 1))
    run_or_warn "start Taildrop receive" \
      systemctl --user start omarchy-tailscale-receive.service || failures=$((failures + 1))
  fi

  if [ "$failures" -eq 0 ]; then
    report_software_progress done 'Tailscale configured'
  else
    report_software_progress fail 'Tailscale configuration failed'
  fi

  # Sign-in stays a manual follow-up when no auth key was provided.
  if [ "$logged_in" = 0 ] && [ -z "${TS_AUTHKEY:-}" ]; then
    note tailscale 'Tailscale → sign in' \
      'Run: sudo tailscale up --accept-routes' \
      'Then: systemctl --user start omarchy-tailscale-receive.service'
  fi
}

install_arch_1password() {
  # The service wraps omarchy-pkg-add 1password 1password-cli and also installs
  # the 1Password Chromium extension policy and re-opens the app, so an already
  # installed pair is reconfigured through the same service instead of skipping
  # those side effects.
  if pacman_package_installed 1password && pacman_package_installed 1password-cli; then
    log "1Password is already installed; running the service to (re)configure it."
    report_software_progress start 'Configuring 1Password…'
    if run_or_warn "configure 1Password service" omarchy install service 1password; then
      report_software_progress done '1Password configured'
    else
      report_software_progress fail '1Password configuration failed'
    fi
  else
    # A failed install must still reach the sign-in action below, as before.
    progress_step 'Installing 1Password…' '1Password installed' \
      '1Password installation failed' \
      "omarchy install service 1password" omarchy install service 1password || true
  fi

  # The installer opens the 1Password app in the background, but signing in is a
  # human step. `5 Keys.sh` skips the SSH key when the CLI is not signed in.
  if [ "${BOOTSTRAP_KEYS:-1}" = 1 ] && ! op whoami >/dev/null 2>&1; then
    report_keys_action
  fi
}

# Superwhisper is Omarchy's packaged dictation app. The vendor's setup-user links
# its launcher, enables superwhisper.service and installs the Omarchy panel; the
# preferences in apps/superwhisper/settings are applied by `4 ConfigFiles.sh`.
install_arch_superwhisper() {
  local model
  if ! has_command superwhisper; then
    warn 'Superwhisper is unavailable; service and model setup skipped.'
    return 0
  fi
  if ! systemctl --user is-enabled --quiet superwhisper.service 2>/dev/null; then
    run_or_warn 'configure Superwhisper user service' bash /usr/share/superwhisper/setup-user || return 0
  fi
  # Offline mode (Cohere Transcribe + S1 Mini) needs about 2.2 GB of models.
  for model in $(superwhisper models show 2>/dev/null |
    jq -r '.processingModes[]? | select(.value == "offline") | .missing[]?'); do
    progress_step "Downloading Superwhisper ${model} model…" "Superwhisper ${model} model ready" \
      "Superwhisper ${model} model download failed" \
      "download Superwhisper ${model} model" superwhisper models download "$model" || true
  done
  run_or_warn 'select Superwhisper dictation' omarchy dictation use superwhisper
}

# T3 Code: the nightly AppImage from pingdotgg/t3code, the same build this laptop
# runs. It updates itself on the nightly channel, so an existing AppImage is never
# replaced here. Menu entry and t3:// links go through ~/.local/bin/t3code-launch
# (bin/t3code-launch, copied by `4 ConfigFiles.sh`), which loads agent API keys
# from 1Password once per app session. The Pond Float v2 theme is also ConfigFiles'.
T3CODE_RELEASES_API='https://api.github.com/repos/pingdotgg/t3code/releases?per_page=30'
T3CODE_DOWNLOAD_BASE='https://github.com/pingdotgg/t3code/releases/download'

# Downloads the newest nightly AppImage to $1 and checks it against the sha512 in
# the release's electron-updater manifest, the same check the in-app updater uses.
download_t3code_appimage() {
  local dest="$1" asset manifest tag tmp expected actual

  case "$(uname -m)" in
    x86_64) asset=T3-Code-Nightly-x86_64.AppImage manifest=nightly-linux.yml ;;
    aarch64 | arm64) asset=T3-Code-Nightly-arm64.AppImage manifest=nightly-linux-arm64.yml ;;
    *) printf 'Unsupported architecture for T3 Code: %s\n' "$(uname -m)" >&2; return 1 ;;
  esac

  tag=$(curl -fsSL "$T3CODE_RELEASES_API" | jq -r --arg asset "$asset" \
    '[.[] | select(.prerelease and (.draft | not) and any(.assets[]; .name == $asset))][0].tag_name // empty') || return 1
  [ -n "$tag" ] || { printf 'No T3 Code nightly release lists %s.\n' "$asset" >&2; return 1; }

  tmp=$(mktemp -d) || return 1
  expected=$(curl -fsSL "$T3CODE_DOWNLOAD_BASE/$tag/$manifest" |
    awk -v asset="$asset" '$1 == "-" && $2 == "url:" { hit = ($3 == asset) } hit && $1 == "sha512:" { print $2; exit }')
  if [ -z "$expected" ]; then
    printf 'No sha512 for %s in %s.\n' "$asset" "$manifest" >&2
    rm -rf "$tmp"; return 1
  fi
  if ! curl -fsSL "$T3CODE_DOWNLOAD_BASE/$tag/$asset" >"$tmp/$asset"; then
    rm -rf "$tmp"; return 1
  fi
  actual=$(openssl dgst -sha512 -binary "$tmp/$asset" | base64 -w0)
  if [ "$actual" != "$expected" ]; then
    printf 'T3 Code AppImage checksum mismatch (%s).\n' "$tag" >&2
    rm -rf "$tmp"; return 1
  fi

  mkdir -p "$(dirname "$dest")" && install -m 755 "$tmp/$asset" "$dest"
  local status=$?
  rm -rf "$tmp"
  return "$status"
}

# Menu entry and icon, only where missing: T3 manages its own URL-handler entry
# (com.t3tools.T3Code.desktop) and the Omarchy theme may ship its own t3code icon.
install_t3code_desktop_entry() {
  local app="$1"
  local entry="$HOME/.local/share/applications/t3code.desktop"
  local icon="$HOME/.local/share/icons/hicolor/512x512/apps/t3code.png"
  local tmp

  if [ ! -e "$entry" ]; then
    mkdir -p "$(dirname "$entry")"
    cat >"$entry" <<EOF
[Desktop Entry]
Name=T3 Code
Exec=$HOME/.local/bin/t3code-launch %U
Terminal=false
Type=Application
Icon=t3code
StartupWMClass=t3code
Comment=Desktop app for coding agents
MimeType=x-scheme-handler/t3code;
Categories=Development;
EOF
  fi

  # Extracting one file runs only the AppImage runtime, not the app. Optional:
  # without the icon the entry still works.
  if [ ! -e "$icon" ] && tmp=$(mktemp -d); then
    if (cd "$tmp" && "$app" --appimage-extract usr/share/icons/hicolor/512x512/apps/t3code.png) >/dev/null 2>&1 &&
       [ -f "$tmp/squashfs-root/usr/share/icons/hicolor/512x512/apps/t3code.png" ]; then
      mkdir -p "$(dirname "$icon")"
      cp "$tmp/squashfs-root/usr/share/icons/hicolor/512x512/apps/t3code.png" "$icon"
    fi
    rm -rf "$tmp"
  fi
}

install_arch_t3code() {
  local app="$HOME/Applications/T3-Code.AppImage"

  if [ -x "$app" ]; then
    log "T3 Code is already installed."
    report_software_progress skip 'T3 Code already installed'
  elif ! progress_step 'Installing T3 Code…' 'T3 Code installed' \
      'T3 Code installation failed' \
      "T3 Code nightly AppImage download" download_t3code_appimage "$app"; then
    return 0
  fi

  install_t3code_desktop_entry "$app"
}

install_arch_packages() {
  # No `omarchy update` here: it stops to ask whether to remove packages and
  # waits for an answer, so it cannot run unattended. Run it by hand *before*
  # this configuration: nothing here syncs the pacman database, so the installs
  # below resolve against whatever the image shipped.
  note system-update 'Omarchy update → run it yourself' \
    'Bootstrap never updates the system: `omarchy update` asks before removing packages.' \
    'Run it before the next bootstrap, so package installs see fresh repos.' \
    'Run: omarchy update'

  remove_stock_omarchy_apps

  log "Ensuring packages are installed with pacman/yay."
  local package
  # Omarchy's own base/hardware installs already cover git, quickshell(-git)
  # and vulkan-{intel,radeon,asahi} for the detected GPU; curl/gnupg/openssh arrive
  # as dependencies. Listing them here was a no-op.
  #
  # libfprint here is `libfprint`, never `libfprint-git`: the AUR build
  # provides+conflicts libfprint, so `pacman -S --noconfirm` answers the conflict
  # prompt N and aborts the whole step -- and it is a downgrade besides.
  for package in \
    fish \
    bat \
    ghostty \
    vim \
    terraform \
    aws-cli-v2 \
    google-cloud-cli \
    bind \
    fwupd \
    cmatrix \
    vlc \
    gsfonts \
    ttf-liberation \
    libfprint \
    fprintd \
    usbutils \
    libcamera \
    libcamera-ipa \
    libcamera-tools \
    pipewire-libcamera \
    gst-plugin-libcamera \
    v4l2loopback-dkms; do
    arch_install_if_missing "$package"
  done

  arch_install_if_missing wtype
  arch_install_if_missing superwhisper-bin
  install_arch_superwhisper

  # Use Omarchy's mise config instead of owning ~/.config/mise/config.toml.
  progress_step 'Installing Node.js…' 'Node.js installed' 'Node.js installation failed' \
    "omarchy install dev-env node" omarchy install dev-env node
  progress_step 'Installing Go…' 'Go installed' 'Go installation failed' \
    "omarchy install dev-env go" omarchy install dev-env go
  # omazed 2.0.1's setup still reads pre-Quattro paths; ConfigFiles installs
  # the compatible theme hook instead.
  if pacman_package_installed zed && pacman_package_installed omazed; then
    log "zed and omazed are already installed."
    report_software_progress skip 'Zed already installed'
  else
    progress_step 'Installing Zed packages…' 'Zed packages installed' \
      'Zed packages installation failed' \
      "omarchy install Zed packages" omarchy pkg add zed omazed
  fi
  # `omarchy install browser zen` wraps omarchy-pkg-aur-add zen-browser-bin and
  # also installs the Firefox policy distribution and the Wayland environment
  # file, so an already installed browser is reconfigured through the same
  # installer instead of skipping those side effects.
  if pacman_package_installed zen-browser-bin; then
    log "zen-browser-bin is already installed; running the installer to (re)configure it."
    report_software_progress start 'Configuring Zen browser…'
    if run_or_warn "configure Zen browser" omarchy install browser zen; then
      report_software_progress done 'Zen browser configured'
    else
      report_software_progress fail 'Zen browser configuration failed'
    fi
  else
    progress_step 'Installing Zen browser…' 'Zen browser installed' \
      'Zen browser installation failed' \
      "omarchy install browser zen" omarchy install browser zen
  fi

  progress_step 'Preparing Zen media libraries…' 'Zen media libraries ready' \
    'Zen media setup failed' 'Zen media compatibility setup' \
    bash "$SCRIPT_DIR/scripts/install/zen-media.sh" || true

  # The bar ships an `andres.tailscale` widget, so the binary has to exist on a
  # fresh laptop. This also enables tailscaled and Taildrop.
  install_arch_tailscale

  install_arch_1password
  install_rtk
  # pi, gh and Claude Code normally arrive with Omarchy's own user provisioning
  # (install/user/mise.sh); this confirms them and installs whatever is missing.
  install_agent_clis
  install_arch_t3code
  install_personal_dev_tools
  install_turso
  install_loom_omarchy_linux
  install_linear_omarchy_plugin

  # Individual optional install failures are warnings. Only failed system update
  # returns non-zero, above, because continuing package work would be unsafe.
  return 0
}
