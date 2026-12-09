# macOS/Homebrew package install.

configure_homebrew_node24() {
  local node24_prefix=""
  local failures=0

  report_software_progress start 'Configuring Node.js 24…'
  node24_prefix="$(brew --prefix node@24 2>/dev/null || true)"
  if [ -z "$node24_prefix" ]; then
    warn "Homebrew node@24 prefix not found."
    failures=$((failures + 1))
  else
    export PATH="${node24_prefix}/bin:${PATH}"

    if ! has_command node; then
      warn "node not found after installing Homebrew node@24. Add ${node24_prefix}/bin to PATH."
      failures=$((failures + 1))
    fi
    if ! has_command npm; then
      warn "npm not found after installing Homebrew node@24. Add ${node24_prefix}/bin to PATH."
      failures=$((failures + 1))
    fi
  fi

  if [ "$failures" -eq 0 ]; then
    report_software_progress done 'Node.js 24 configured'
  else
    report_software_progress fail 'Node.js 24 configuration failed'
  fi
}

install_macos_packages() {
  ensure_homebrew || return 0

  log "Updating Homebrew."
  progress_step 'Updating Homebrew…' 'Homebrew updated' 'Homebrew update failed' \
    "Homebrew update" brew update

  log "Ensuring CLI packages are installed with Homebrew."
  local package
  for package in git fish bat vim mise 1password-cli rtk node@24 google-cloud-sdk \
    awscli btop eza fd fzf ripgrep zoxide; do
    brew_install_formula_if_missing "$package"
  done
  # homebrew-core froze terraform at its last MPL release; HashiCorp's tap is current.
  brew_install_formula_if_missing terraform hashicorp/tap/terraform

  configure_homebrew_node24
  progress_step 'Installing Go…' 'Go installed' 'Go installation failed' \
    "mise install Go" mise use -g go@latest
  install_rtk
  # Owns gh here too, so the formula loop above deliberately omits it.
  install_agent_clis

  log "Ensuring applications are installed with Homebrew Cask."
  local cask
  for cask in ghostty zed; do
    brew_install_cask_if_missing "$cask" "$cask"
  done
  brew_install_cask_if_missing aerospace nikitabobko/tap/aerospace

  # Chrome and Docker are often installed by hand from their own downloads; do
  # not install a second copy. playwright-cli drives Chrome on macOS.
  if [ -d "/Applications/Google Chrome.app" ]; then
    log "Google Chrome already exists in /Applications."
    report_software_progress skip 'Google Chrome already installed'
  else
    brew_install_cask_if_missing google-chrome google-chrome
  fi
  if [ -d "/Applications/Docker.app" ]; then
    log "Docker Desktop already exists in /Applications."
    report_software_progress skip 'Docker Desktop already installed'
  else
    brew_install_cask_if_missing docker-desktop docker-desktop
  fi

  # T3 Code nightly, the channel the Omarchy laptop runs. It updates itself, and
  # a copy dragged in from the DMG is left alone.
  if [ -d "/Applications/T3 Code (Nightly).app" ]; then
    log "T3 Code already exists in /Applications."
    report_software_progress skip 'T3 Code already installed'
  else
    brew_install_cask_if_missing t3-code@nightly t3-code@nightly
  fi

  # 1Password is often installed outside Homebrew; do not install a second copy.
  if [ -d "/Applications/1Password.app" ]; then
    log "1Password app already exists in /Applications."
    report_software_progress skip '1Password already installed'
  else
    brew_install_cask_if_missing 1password 1password
  fi

  install_personal_dev_tools
  install_turso
}
