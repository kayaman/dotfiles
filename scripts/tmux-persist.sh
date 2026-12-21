#!/usr/bin/env bash
# Crash-proof tmux sessions. tmux-resurrect + tmux-continuum (configured at the
# end of the stowed tmux.conf) autosave every 15 min and restore when the tmux
# server starts; a systemd user unit starts the server at boot, so a crash or
# reboot needs no login or keypress to bring the sessions back. The tmux.conf
# block documents the silent-failure traps this component is built around.

TMUX_PERSIST_UNIT="tmux-persist.service" # never tmux.service: continuum disables that name
TMUX_PERSIST_PLUGINS=(tpm tmux-resurrect tmux-continuum)

# ~/.config/tmux is the stowed (folded) repo dir, so plugins stay out of it.
tmux_persist_plugin_dir() { echo "$HOME/.tmux/plugins"; }
tmux_persist_unit_dir() { echo "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"; }
tmux_persist_user() { echo "${USER:-$(id -un)}"; }

tmux_persist_systemd_available() {
  command -v systemctl &> /dev/null && systemctl --user show-environment &> /dev/null
}

tmux_persist_plugins_present() {
  local p dir
  dir="$(tmux_persist_plugin_dir)"
  for p in "${TMUX_PERSIST_PLUGINS[@]}"; do
    [[ -d "$dir/$p" ]] || return 1
  done
}

tmux_persist_unit_present() {
  local unit
  unit="$(tmux_persist_unit_dir)/$TMUX_PERSIST_UNIT"
  [[ -f "$unit" && ! -L "$unit" ]] \
    && cmp -s "$DOTFILES/systemd/$TMUX_PERSIST_UNIT" "$unit" \
    && systemctl --user is-enabled --quiet "$TMUX_PERSIST_UNIT"
}

# continuum saves ONLY through a #() hook it appends to status-right; a theme
# line that sets status-right after TPM runs wipes it without any error.
tmux_persist_hook_present() {
  tmux show-options -gv status-right 2> /dev/null | grep -qF continuum_save.sh
}

tmux_persist_present() {
  tmux_persist_plugins_present || return 1
  if tmux_persist_systemd_available; then
    tmux_persist_unit_present || return 1
  fi
  if tmux has-session 2> /dev/null; then
    tmux_persist_hook_present || return 1
  fi
}

# The predecessor repo (tmux-claude-resurrect) linked its unit from its own
# checkout, first as tmux.service, then as tmux-claude-resurrect.service.
# Unlink only those, and never stop them: ExecStop kills every session.
tmux_persist_remove_legacy_units() {
  local dir name link
  dir="$(tmux_persist_unit_dir)"
  for name in tmux.service tmux-claude-resurrect.service; do
    for link in "$dir/$name" "$dir/default.target.wants/$name"; do
      [[ -L "$link" && "$(readlink "$link")" == */tmux-claude-resurrect/* ]] || continue
      rm -f "$link" || return 1
      info "Removed legacy unit link: ${link#"$HOME"/}"
    done
  done
}

# Linger starts the user manager, and so tmux, at boot before any login.
# Best effort: without it tmux still starts, and restores, at login.
tmux_persist_enable_linger() {
  local user
  user="$(tmux_persist_user)"
  [[ "$(loginctl show-user "$user" -p Linger --value 2> /dev/null)" == yes ]] && return 0
  loginctl enable-linger "$user" 2> /dev/null \
    || sudo loginctl enable-linger "$user" 2> /dev/null \
    || warn "Could not enable linger for $user: tmux will start at login, not at boot"
  return 0
}

install_tmux_persist() {
  section "tmux session persistence"
  local p dir unit
  dir="$(tmux_persist_plugin_dir)"
  for p in "${TMUX_PERSIST_PLUGINS[@]}"; do
    [[ -d "$dir/$p" ]] && continue
    # Cloned directly: TPM's own installer is a silent no-op outside tmux.
    git clone --quiet --depth=1 "https://github.com/tmux-plugins/$p" "$dir/$p" || {
      err "Could not clone tmux plugin $p"
      return 1
    }
  done

  if tmux_persist_systemd_available; then
    unit="$(tmux_persist_unit_dir)/$TMUX_PERSIST_UNIT"
    tmux_persist_remove_legacy_units || return 1
    mkdir -p "$(tmux_persist_unit_dir)" || return 1
    # Copied, not linked: `systemctl disable` deletes a linked unit outright,
    # and rm first so a stale link can never be written through into the repo.
    rm -f "$unit" || return 1
    install -m 0644 "$DOTFILES/systemd/$TMUX_PERSIST_UNIT" "$unit" || return 1
    systemctl --user daemon-reload || return 1
    # Enable only: starting fails while a server already runs, and stopping
    # (ExecStop) would kill every session.
    systemctl --user enable "$TMUX_PERSIST_UNIT" || return 1
    tmux_persist_enable_linger
  else
    warn "No systemd user manager: tmux will not start at boot (save/restore still work)"
  fi

  # Reload a running server so continuum's save hook registers now. Plain
  # `tmux source-file` on purpose: continuum counts a `tmux -L/-S ...` client
  # as a second server and then silently disables autosave.
  if tmux has-session 2> /dev/null; then
    tmux source-file "${XDG_CONFIG_HOME:-$HOME/.config}/tmux/tmux.conf" || return 1
  fi
  tmux_persist_present || {
    err "tmux session persistence is not fully active (see: bash install.sh doctor)"
    return 1
  }
  ok "tmux sessions persist: autosave every 15 min, restore when the server starts"
}
