#!/usr/bin/env bash
# Hermetic tests: no downloads, sudo, systemd, or system configuration changes.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/home" PATH="/usr/bin:/bin"
# CI runners set XDG_CONFIG_HOME outside the temporary HOME.
unset XDG_CURRENT_DESKTOP XDG_CONFIG_HOME
mkdir -p "$HOME"

# shellcheck source=install.sh
source "$ROOT/install.sh"

fail() {
  echo "FAIL: $*" >&2
  exit 1
}
ARCH=amd64
DISTRO=ubuntu
parse_args
want opencode && fail "OpenCode should be opt-in"
want keyd || fail "keyd should be enabled by default"
parse_args --with opencode,keyd
want opencode || fail "--with opencode did not enable it"
want keyd || fail "--with keyd did not enable it"
ARCH=armhf
component_supported opencode && fail "OpenCode should not claim ARM32 support"
ARCH=arm64
component_supported opencode || fail "OpenCode should support ARM64"
ARCH=amd64

# Mock the official installer and verify it is not allowed to edit shell files.
curl() {
  cat << 'EOF'
[[ "$*" == "--no-modify-path" ]] || exit 1
mkdir -p "$HOME/.opencode/bin"
printf '#!/bin/sh\n' > "$HOME/.opencode/bin/opencode"
chmod +x "$HOME/.opencode/bin/opencode"
EOF
}
component_present opencode && fail "OpenCode should initially be absent"
install_opencode
component_present opencode || fail "OpenCode binary was not found"
curl() { fail "OpenCode was downloaded on a second install"; }
install_opencode
rm "$HOME/.opencode/bin/opencode"
curl() { return 1; }
if install_opencode; then fail "OpenCode download failure was ignored"; fi

DOTFILES="$tmp/repo"
KEYD_CONFIG_DIR="$tmp/etc/keyd"
mkdir -p "$DOTFILES/stow/keyd/.config/keyd" "$KEYD_CONFIG_DIR"
source_config="$DOTFILES/stow/keyd/.config/keyd/default.conf"
cp "$ROOT/stow/keyd/.config/keyd/default.conf" "$source_config"
sudo() { "$@"; }
keyd_systemd_available() { return 0; }
keyd() {
  printf 'keyd %s\n' "$*" >> "$tmp/calls"
  if [[ "$1" == check && $# -gt 1 ]] && grep -q INVALID "$2"; then return 1; fi
  return 0
}
systemctl() {
  printf 'systemctl %s\n' "$*" >> "$tmp/calls"
  case "$1" in
    daemon-reload) return 0 ;;
    enable) touch "$tmp/enabled" "$tmp/active" ;;
    is-enabled) [[ -e "$tmp/enabled" ]] ;;
    is-active) [[ -e "$tmp/active" ]] ;;
    *) return 1 ;;
  esac
}

# A pre-existing, different system config must not be overwritten.
printf 'local configuration\n' > "$KEYD_CONFIG_DIR/default.conf"
if install_keyd; then fail "keyd accepted a conflicting config"; fi
grep -qx 'local configuration' "$KEYD_CONFIG_DIR/default.conf" || fail "local config changed"
[[ ! -e "$tmp/calls" ]] || fail "service touched despite a conflicting config"
rm "$KEYD_CONFIG_DIR/default.conf"

install_keyd
keyd_present || fail "keyd not reported as present after install"
cmp -s "$source_config" "$KEYD_CONFIG_DIR/default.conf" || fail "config not installed"
cmp -s "$source_config" "$KEYD_CONFIG_DIR/.dotfiles-default" || fail "baseline not installed"
rm "$tmp/active"
keyd_present && fail "doctor missed the stopped service"
touch "$tmp/active"
install_keyd

# Managed changes propagate; invalid source and local changes do not.
printf '\n# updated mapping\n' >> "$source_config"
keyd_present && fail "doctor missed an out-of-date config"
install_keyd
cmp -s "$source_config" "$KEYD_CONFIG_DIR/default.conf" || fail "managed update not applied"
printf '\nINVALID\n' >> "$source_config"
if install_keyd; then fail "invalid source was accepted"; fi
! grep -q INVALID "$KEYD_CONFIG_DIR/default.conf" || fail "invalid source was installed"
cp "$KEYD_CONFIG_DIR/.dotfiles-default" "$source_config"
printf '# locally edited\n' >> "$KEYD_CONFIG_DIR/default.conf"
calls_before="$(wc -l < "$tmp/calls")"
if install_keyd; then fail "local edits were overwritten"; fi
grep -q 'locally edited' "$KEYD_CONFIG_DIR/default.conf" || fail "local edits lost"
[[ "$(wc -l < "$tmp/calls")" == "$calls_before" ]] || fail "service touched despite local edits"

rm "$KEYD_CONFIG_DIR/default.conf"
ln -s "$source_config" "$KEYD_CONFIG_DIR/default.conf"
keyd_present && fail "doctor accepted a symlinked system config"
if install_keyd; then fail "keyd accepted a symlinked system config"; fi
[[ -L "$KEYD_CONFIG_DIR/default.conf" ]] || fail "system config symlink was replaced"

# GNOME bindings are preserved and repeated installs are idempotent.
export XDG_CURRENT_DESKTOP=GNOME
printf "%s\n" "['Print', '<Shift>F12']" > "$tmp/bindings"
gsettings() {
  case "$1" in
    get) cat "$tmp/bindings" ;;
    set) printf '%s\n' "$4" > "$tmp/bindings" ;;
    *) return 1 ;;
  esac
}
keyd_gnome_screenshot_present && fail "missing shortcut was reported present"
keyd_configure_gnome_screenshot
keyd_gnome_screenshot_present || fail "GNOME shortcut was not configured"
grep -q "'<Shift>F12'" "$tmp/bindings" || fail "existing shortcut was lost"
cp "$tmp/bindings" "$tmp/bindings-before"
keyd_configure_gnome_screenshot
cmp -s "$tmp/bindings" "$tmp/bindings-before" || fail "GNOME shortcut duplicated"
printf '%s\n' '@as []' > "$tmp/bindings"
keyd_configure_gnome_screenshot
keyd_gnome_screenshot_present || fail "empty GNOME bindings were not handled"

# The emoji shortcut preserves other custom bindings and is idempotent.
mkdir -p "$tmp/emoji"
printf "%s\n" "['/existing/']" > "$tmp/emoji/custom-keybindings"
emoji-picker() { :; }
gsettings() {
  local action="$1" key="$3"
  case "$action" in
    get)
      if [[ -f "$tmp/emoji/$key" ]]; then
        cat "$tmp/emoji/$key"
      else
        printf "''\n"
      fi
      ;;
    set)
      case "$key" in
        custom-keybindings) printf '%s\n' "$4" > "$tmp/emoji/$key" ;;
        *) printf "'%s'\n" "$4" > "$tmp/emoji/$key" ;;
      esac
      ;;
    *) return 1 ;;
  esac
}
keyd_gnome_emoji_present && fail "missing emoji shortcut was reported present"
keyd_configure_gnome_emoji
keyd_gnome_emoji_present || fail "emoji shortcut was not configured"
grep -q "'/existing/'" "$tmp/emoji/custom-keybindings" || fail "existing custom shortcut was lost"
cp "$tmp/emoji/custom-keybindings" "$tmp/emoji/before"
keyd_configure_gnome_emoji
cmp -s "$tmp/emoji/custom-keybindings" "$tmp/emoji/before" || fail "emoji shortcut duplicated"

# Fedora: the unversioned `nodejs` package conflicts with any nodejsNN-bin that
# already owns /usr/bin/node, so it must only be requested on a Node-less box.
DISTRO=fedora
install_shfmt_binary() { :; }
sudo() { printf '%s\n' "$*" > "$tmp/dnf-args"; }
rpm() { [[ "$*" == "-q --whatprovides /usr/bin/node" && -n "${NODE_OWNER:-}" ]]; }
NODE_OWNER=nodejs24-bin install_system_packages > /dev/null
grep -qw nodejs "$tmp/dnf-args" && fail "requested nodejs over an installed nodejs24-bin"
grep -qw zsh "$tmp/dnf-args" || fail "other Fedora packages were dropped"
NODE_OWNER='' install_system_packages > /dev/null
grep -qw nodejs "$tmp/dnf-args" || fail "fresh Fedora box did not get nodejs"
grep -qw npm "$tmp/dnf-args" || fail "fresh Fedora box did not get npm"
unset -f rpm

# Solaar diverts the MX Keys S Screen Lock key once and reloads stale rules.
unset WAYLAND_DISPLAY DISPLAY
mkdir -p "$HOME/.config/solaar" "$tmp/solaar"
cp "$ROOT/stow/solaar/.config/solaar/rules.yaml" "$tmp/solaar/rules.yaml"
ln -s "$tmp/solaar/rules.yaml" "$HOME/.config/solaar/rules.yaml"
touch -h -d '-1 minute' "$HOME/.config/solaar/rules.yaml" "$tmp/solaar/rules.yaml"
printf 'Regular\n' > "$tmp/solaar/state"
solaar() {
  printf 'solaar %s\n' "$*" >> "$tmp/solaar/calls"
  [[ ! -e "$tmp/solaar/offline" && "$1|$2|$3" == "config|MX Keys S|divert-keys" ]] || return 1
  # While a fresh Solaar sets the device up, the CLI cannot see its settings.
  rm "$tmp/solaar/starting" 2> /dev/null && return 1
  # A running Solaar saves forwarded changes asynchronously; stopping it then loses them.
  [[ $# -eq 5 && -e "$tmp/solaar/running" ]] && printf 'set-while-running\n' >> "$tmp/solaar/calls"
  [[ $# -eq 5 ]] && printf '%s\n' "$5" > "$tmp/solaar/state"
  printf 'divert-keys = {Calculator:Regular, Screen Lock:%s}\n' "$(cat "$tmp/solaar/state")"
}
pgrep() { [[ -e "$tmp/solaar/running" ]] && echo 4242; }
ps() { cat "$tmp/solaar/age"; }
pkill() { rm -f "$tmp/solaar/running"; }
setsid() {
  touch "$tmp/solaar/running" "$tmp/solaar/starting"
  printf '0\n' > "$tmp/solaar/age"
  printf 'start\n' >> "$tmp/solaar/calls"
}

touch "$tmp/solaar/offline"
install_solaar > /dev/null || fail "a disconnected keyboard failed the Solaar install"
grep -qx Regular "$tmp/solaar/state" || fail "diverted a key on a disconnected keyboard"
rm "$tmp/solaar/offline"

touch "$tmp/solaar/running"
printf '3600\n' > "$tmp/solaar/age"
solaar_present && fail "an undiverted Screen Lock key was reported present"
install_solaar > /dev/null 2>&1 || fail "install read the key state while Solaar was starting"
rm -f "$tmp/solaar/starting"
solaar_present || fail "Screen Lock key was not diverted"
grep -qx set-while-running "$tmp/solaar/calls" && fail "diverted the key while Solaar was running"
grep -qx start "$tmp/solaar/calls" || fail "Solaar was not restarted to load its rules"

: > "$tmp/solaar/calls"
install_solaar > /dev/null
grep -q -e 'Diverted$' -e '^start$' "$tmp/solaar/calls" && fail "second run changed a configured Solaar"

rm "$tmp/solaar/running"
install_solaar > /dev/null
grep -qx start "$tmp/solaar/calls" && fail "Solaar was started without a graphical session"
WAYLAND_DISPLAY=wayland-0 install_solaar > /dev/null
grep -qx start "$tmp/solaar/calls" || fail "a stopped Solaar was not started"

echo 'PASS: OpenCode, keyd, Fedora package and Solaar checks'
