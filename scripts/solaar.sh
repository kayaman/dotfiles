#!/usr/bin/env bash
# The MX Keys S Screen Lock key sends Super+L, which keyd cannot tell apart
# from a typed Super+L. Solaar diverts the key over HID++ instead, so the rule
# in ~/.config/solaar/rules.yaml can press Ctrl+E (the Claude extension's
# side-panel toggle in Chrome) while Super+L still locks the screen.
SOLAAR_DEVICE="MX Keys S"
SOLAAR_KEY="Screen Lock"
SOLAAR_PROCESS='bin/solaar( |$)'

solaar_rules_file() {
  printf '%s\n' "${XDG_CONFIG_HOME:-$HOME/.config}/solaar/rules.yaml"
}

# Fails while the keyboard is off or switched to another host.
solaar_divert_state() {
  solaar config "$SOLAAR_DEVICE" divert-keys 2> /dev/null
}

solaar_present() {
  command -v solaar &> /dev/null && [[ -f "$(solaar_rules_file)" ]] || return 1
  [[ "$(solaar_divert_state)" == *"$SOLAAR_KEY:Diverted"* ]]
}

# Solaar reads rules.yaml only at startup: is the instance older than the
# stowed link or its target?
solaar_rules_stale() {
  local age rules changed target
  age="$(ps -o etimes= -p "$1")" || return 1
  rules="$(solaar_rules_file)"
  changed="$(stat -c %Y "$rules")" || return 1
  target="$(stat -L -c %Y "$rules")" || return 1
  ((target > changed)) && changed="$target"
  (($(date +%s) - age < changed))
}

# Solaar is single-instance: a new one exits while the old one is alive.
solaar_stop() {
  local _
  pkill -f "$SOLAAR_PROCESS" || return 1
  for _ in {1..25}; do
    pgrep -f "$SOLAAR_PROCESS" > /dev/null || return 0
    sleep 0.2
  done
  err "Solaar did not stop"
  return 1
}

install_solaar() {
  section "Solaar"
  if ! command -v solaar &> /dev/null; then
    case "$DISTRO" in
      opensuse) sudo zypper install -y solaar || return 1 ;;
      ubuntu | raspberry) sudo apt-get install -y solaar || return 1 ;;
      fedora) sudo dnf install -y solaar || return 1 ;;
      *)
        err "Unknown distro '$DISTRO'; install Solaar manually"
        return 1
        ;;
    esac
  fi
  [[ -f "$(solaar_rules_file)" ]] || {
    err "Solaar rules are not stowed: $(solaar_rules_file)"
    return 1
  }
  local state pid divert=0 start=0
  if ! state="$(solaar_divert_state)"; then
    warn "$SOLAAR_DEVICE is not connected to this computer; rerun once it is"
    return 0
  fi
  [[ "$state" == *"$SOLAAR_KEY:Diverted"* ]] || divert=1
  if pid="$(pgrep -o -f "$SOLAAR_PROCESS")"; then
    # A running Solaar saves a forwarded change asynchronously and loses it
    # when stopped, so change settings only while it is down.
    if ((divert)) || solaar_rules_stale "$pid"; then
      solaar_stop || return 1
      start=1
    fi
  elif [[ -n "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ]]; then
    start=1
  fi
  if ((divert)); then
    solaar config "$SOLAAR_DEVICE" divert-keys "$SOLAAR_KEY" Diverted > /dev/null || return 1
  fi
  # Verify before starting: a starting Solaar briefly hides the device's
  # settings from the CLI.
  solaar_present || {
    err "$SOLAAR_KEY is not diverted on $SOLAAR_DEVICE"
    return 1
  }
  if ((start)); then
    setsid -f solaar --window=hide > /dev/null 2>&1 || return 1
    ok "Started Solaar with the dotfiles rules"
  fi
  ok "$SOLAAR_KEY key toggles the Claude side panel in Chrome"
}
