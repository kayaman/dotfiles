#!/usr/bin/env bash
# keyd's daemon reads /etc/keyd, not ~/.config/keyd. The latter is the
# stowed source; copy it to a root-owned system file, never a user-owned link.
KEYD_CONFIG_DIR=/etc/keyd

keyd_gnome_session() {
  [[ "${XDG_CURRENT_DESKTOP:-}" == *GNOME* ]] && command -v gsettings &> /dev/null
}

# Preserve the user's other screenshot shortcuts.
keyd_gnome_screenshot_present() {
  keyd_gnome_session || return 0
  local bindings
  bindings="$(gsettings get org.gnome.shell.keybindings show-screenshot-ui)" || return 1
  [[ "$bindings" == *'<Super><Shift>s'* ]]
}

keyd_configure_gnome_screenshot() {
  keyd_gnome_session || return 0
  keyd_gnome_screenshot_present && return 0
  local bindings updated
  bindings="$(gsettings get org.gnome.shell.keybindings show-screenshot-ui)" || return 1
  case "$bindings" in
    "[]" | "@as []") updated="['<Super><Shift>s']" ;;
    *']') updated="${bindings%]} , '<Super><Shift>s']" ;;
    *)
      err "Unexpected GNOME screenshot binding: $bindings"; return 1
      ;;
  esac
  gsettings set org.gnome.shell.keybindings show-screenshot-ui "$updated" || return 1
  keyd_gnome_screenshot_present
}

keyd_present() {
  command -v keyd &> /dev/null \
    && [[ ! -L "$KEYD_CONFIG_DIR/default.conf" && ! -L "$KEYD_CONFIG_DIR/.dotfiles-default" ]] \
    && cmp -s "$DOTFILES/stow/keyd/.config/keyd/default.conf" "$KEYD_CONFIG_DIR/default.conf" \
    && cmp -s "$DOTFILES/stow/keyd/.config/keyd/default.conf" "$KEYD_CONFIG_DIR/.dotfiles-default" \
    && command -v systemctl &> /dev/null \
    && systemctl is-enabled --quiet keyd \
    && systemctl is-active --quiet keyd \
    && keyd_gnome_screenshot_present
}

keyd_systemd_available() {
  command -v systemctl &> /dev/null && [[ -d /run/systemd/system ]]
}

# Only replace the previous dotfiles-managed version, not local edits. The
# root-owned baseline is not named *.conf, so keyd will not load it.
keyd_config_can_install() {
  local source="$1" dest="$2/default.conf" baseline="$2/.dotfiles-default"
  if sudo test -L "$dest" || sudo test -L "$baseline"; then
    err "keyd config or its baseline is a symlink; resolve it manually: $dest"
    return 1
  fi
  if sudo test -e "$dest" && ! sudo cmp -s "$source" "$dest" \
    && ! sudo cmp -s "$baseline" "$dest"; then
    err "Existing keyd config differs from the managed version: $dest"
    err "Preserve or merge it manually before enabling this component."
    return 1
  fi
}

install_keyd_binary() (
  local tmp
  tmp="$(mktemp -d)" || return 1
  trap 'rm -rf "$tmp"' EXIT
  git clone --quiet --depth=1 --branch "$KEYD_VERSION" https://github.com/rvaiya/keyd.git "$tmp/keyd" || return 1
  make -C "$tmp/keyd" || return 1
  sudo make -C "$tmp/keyd" install || return 1
)

install_keyd() {
  section "keyd"
  local source="$DOTFILES/stow/keyd/.config/keyd/default.conf"
  [[ -f "$source" ]] || {
    err "keyd source config not found: $source"
    return 1
  }
  keyd_systemd_available || {
    err "keyd requires a running systemd service manager"
    return 1
  }
  keyd_config_can_install "$source" "$KEYD_CONFIG_DIR" || return 1

  if ! command -v keyd &> /dev/null; then
    install_keyd_binary || return 1
  fi
  command -v keyd &> /dev/null || {
    err "keyd binary not found after install"
    return 1
  }
  # keyd 2.6+ can validate before touching a running keyboard service.
  sudo keyd check "$source" || {
    err "keyd config validation failed (keyd 2.6+ required)"
    return 1
  }
  sudo install -d -m 0755 "$KEYD_CONFIG_DIR" || return 1
  sudo install -m 0644 "$source" "$KEYD_CONFIG_DIR/default.conf" || return 1
  sudo install -m 0644 "$source" "$KEYD_CONFIG_DIR/.dotfiles-default" || return 1
  sudo keyd check || {
    err "Installed keyd configs failed validation; service not started or reloaded"
    return 1
  }
  sudo systemctl daemon-reload || return 1
  sudo systemctl enable --now keyd || return 1
  sudo keyd reload || return 1
  keyd_configure_gnome_screenshot || return 1
  keyd_present || {
    err "keyd is not enabled and active with the expected config"
    return 1
  }
  ok "keyd enabled with the dotfiles mappings"
}
