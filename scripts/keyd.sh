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

# GNOME receives the keyboard's emoji key as Ctrl+Alt+Shift+Super+Space.
KEYD_EMOJI_PATH=/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/dotfiles-emoji/
KEYD_EMOJI_SCHEMA=org.gnome.settings-daemon.plugins.media-keys.custom-keybinding
KEYD_EMOJI_BINDING='<Control><Alt><Shift><Super>space'

KEYD_LAIZY_PATH=/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/dotfiles-laizy/
KEYD_LAIZY_SCHEMA=org.gnome.settings-daemon.plugins.media-keys.custom-keybinding
KEYD_LAIZY_BINDING='<Control><Alt><Shift><Super>F15'
KEYD_LAIZY_LAUNCHER='gtk-launch chrome-dlikfckfjbbkflfoaclfflgdhmpcjmdl-Default'

keyd_gnome_laizy_present() {
  keyd_gnome_session || return 0
  local bindings binding command
  bindings="$(gsettings get org.gnome.settings-daemon.plugins.media-keys custom-keybindings)" || return 1
  binding="$(gsettings get "$KEYD_LAIZY_SCHEMA:$KEYD_LAIZY_PATH" binding)" || return 1
  command="$(gsettings get "$KEYD_LAIZY_SCHEMA:$KEYD_LAIZY_PATH" command)" || return 1
  [[ "$bindings" == *"$KEYD_LAIZY_PATH"* && "$binding" == "'$KEYD_LAIZY_BINDING'" && "$command" == "'$KEYD_LAIZY_LAUNCHER'" ]]
}

keyd_configure_gnome_laizy() {
  keyd_gnome_session || return 0
  keyd_gnome_laizy_present && return 0
  local bindings updated
  command -v gtk-launch &> /dev/null || {
    err "gtk-launch is required for the Laizy PWA shortcut"
    return 1
  }
  bindings="$(gsettings get org.gnome.settings-daemon.plugins.media-keys custom-keybindings)" || return 1
  case "$bindings" in
    "[]" | "@as []") updated="['$KEYD_LAIZY_PATH']" ;;
    *']') updated="${bindings%]}, '$KEYD_LAIZY_PATH']" ;;
    *)
      err "Unexpected GNOME custom shortcut list: $bindings"; return 1
      ;;
  esac
  gsettings set "$KEYD_LAIZY_SCHEMA:$KEYD_LAIZY_PATH" name 'Laizy PWA' || return 1
  gsettings set "$KEYD_LAIZY_SCHEMA:$KEYD_LAIZY_PATH" command "$KEYD_LAIZY_LAUNCHER" || return 1
  gsettings set "$KEYD_LAIZY_SCHEMA:$KEYD_LAIZY_PATH" binding "$KEYD_LAIZY_BINDING" || return 1
  if [[ "$bindings" != *"$KEYD_LAIZY_PATH"* ]]; then
    gsettings set org.gnome.settings-daemon.plugins.media-keys custom-keybindings "$updated" || return 1
  fi
  keyd_gnome_laizy_present
}

keyd_gnome_emoji_present() {
  keyd_gnome_session || return 0
  local bindings binding command picker
  picker="$(command -v emoji-picker)" || return 1
  bindings="$(gsettings get org.gnome.settings-daemon.plugins.media-keys custom-keybindings)" || return 1
  binding="$(gsettings get "$KEYD_EMOJI_SCHEMA:$KEYD_EMOJI_PATH" binding)" || return 1
  command="$(gsettings get "$KEYD_EMOJI_SCHEMA:$KEYD_EMOJI_PATH" command)" || return 1
  [[ "$bindings" == *"$KEYD_EMOJI_PATH"* && "$binding" == "'$KEYD_EMOJI_BINDING'" && "$command" == "'$picker'" ]]
}

keyd_configure_gnome_emoji() {
  keyd_gnome_session || return 0
  keyd_gnome_emoji_present && return 0
  local bindings updated picker
  picker="$(command -v emoji-picker)" || {
    err "The Emoji Picker app is required for the GNOME shortcut"
    return 1
  }
  bindings="$(gsettings get org.gnome.settings-daemon.plugins.media-keys custom-keybindings)" || return 1
  case "$bindings" in
    "[]" | "@as []") updated="['$KEYD_EMOJI_PATH']" ;;
    *']') updated="${bindings%]}, '$KEYD_EMOJI_PATH']" ;;
    *)
      err "Unexpected GNOME custom shortcut list: $bindings"; return 1
      ;;
  esac
  gsettings set "$KEYD_EMOJI_SCHEMA:$KEYD_EMOJI_PATH" name 'Emoji picker' || return 1
  gsettings set "$KEYD_EMOJI_SCHEMA:$KEYD_EMOJI_PATH" command "$picker" || return 1
  gsettings set "$KEYD_EMOJI_SCHEMA:$KEYD_EMOJI_PATH" binding "$KEYD_EMOJI_BINDING" || return 1
  if [[ "$bindings" != *"$KEYD_EMOJI_PATH"* ]]; then
    gsettings set org.gnome.settings-daemon.plugins.media-keys custom-keybindings "$updated" || return 1
  fi
  keyd_gnome_emoji_present
}

keyd_gnome_focus_present() {
  keyd_gnome_session || return 0
  python3 "$DOTFILES/scripts/gnome-app-focus.py" --check
}

keyd_configure_gnome_focus() {
  keyd_gnome_session || return 0
  python3 "$DOTFILES/scripts/gnome-app-focus.py"
}

keyd_present() {
  command -v keyd &> /dev/null \
    && [[ ! -L "$KEYD_CONFIG_DIR/default.conf" && ! -L "$KEYD_CONFIG_DIR/.dotfiles-default" ]] \
    && cmp -s "$DOTFILES/stow/keyd/.config/keyd/default.conf" "$KEYD_CONFIG_DIR/default.conf" \
    && cmp -s "$DOTFILES/stow/keyd/.config/keyd/default.conf" "$KEYD_CONFIG_DIR/.dotfiles-default" \
    && command -v systemctl &> /dev/null \
    && systemctl is-enabled --quiet keyd \
    && systemctl is-active --quiet keyd \
    && keyd_gnome_screenshot_present \
    && keyd_gnome_emoji_present \
    && keyd_gnome_laizy_present \
    && keyd_gnome_focus_present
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
  keyd_configure_gnome_emoji || return 1
  keyd_configure_gnome_laizy || return 1
  keyd_configure_gnome_focus || return 1
  keyd_present || {
    err "keyd is not enabled and active with the expected config"
    return 1
  }
  ok "keyd enabled with the dotfiles mappings"
}
