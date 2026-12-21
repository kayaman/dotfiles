#!/usr/bin/env bash
# Hermetic tests for the tmux-persist component: no network, systemd, linger
# or real tmux server. Every external command is stubbed below; a stray real
# `tmux` call would hit the user's live server (its socket is per-UID, not
# per-$HOME), so the stub must stay in place for the whole file.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/home" PATH="/usr/bin:/bin" USER=tester
unset XDG_CONFIG_HOME
mkdir -p "$HOME"

# shellcheck source=install.sh
source "$ROOT/install.sh"

fail() {
  echo "FAIL: $*" >&2
  exit 1
}
calls="$tmp/calls"
: > "$calls"
log() { printf '%s\n' "$*" >> "$calls"; }
called() { grep -qE "$1" "$calls"; }

# ── Stubs ────────────────────────────────────────────────────
CLONE_FAILS=0 SYSTEMD_UP=1 LINGER=no LINGER_LOCKED=0 TMUX_RUNNING=0
HOOK="#($HOME/.tmux/plugins/tmux-continuum/scripts/continuum_save.sh)"
STATUS_RIGHT="${HOOK}#[fg=blue] %H:%M"
git() {
  log "git $*"
  [[ "$1" == clone && "$CLONE_FAILS" == 0 ]] || return 1
  mkdir -p "${*: -1}"
}
systemctl() {
  log "systemctl $*"
  [[ "$SYSTEMD_UP" == 1 ]] || return 1
  local wants
  wants="$(tmux_persist_unit_dir)/default.target.wants"
  case "$*" in
    "--user show-environment" | "--user daemon-reload") return 0 ;;
    "--user enable $TMUX_PERSIST_UNIT")
      mkdir -p "$wants"
      ln -sf "../$TMUX_PERSIST_UNIT" "$wants/$TMUX_PERSIST_UNIT"
      ;;
    "--user is-enabled --quiet $TMUX_PERSIST_UNIT") [[ -L "$wants/$TMUX_PERSIST_UNIT" ]] ;;
    *) return 1 ;; # start/stop/restart/--now are never acceptable
  esac
}
loginctl() {
  log "loginctl $*"
  case "$*" in
    "show-user $USER -p Linger --value") echo "$LINGER" ;;
    "enable-linger $USER") [[ "$LINGER_LOCKED" == 0 ]] && LINGER=yes ;;
    *) return 1 ;;
  esac
}
sudo() {
  log "sudo $*"
  [[ "$LINGER_LOCKED" == 0 ]] && "$@"
}
tmux() {
  log "tmux $*"
  case "$1" in
    has-session) [[ "$TMUX_RUNNING" == 1 ]] ;;
    source-file) return 0 ;;
    show-options) echo "$STATUS_RIGHT" ;;
    *) return 1 ;;
  esac
}

DOTFILES="$ROOT"
unit_dir="$HOME/.config/systemd/user"
unit_file="$unit_dir/$TMUX_PERSIST_UNIT"
plugin_dir="$HOME/.tmux/plugins"

# ── Registration ─────────────────────────────────────────────
parse_args
want tmux-persist || fail "tmux-persist should be enabled by default"
parse_args --without tmux-persist
want tmux-persist && fail "--without tmux-persist did not disable it"
parse_args

# ── Unit name: continuum owns tmux.service ───────────────────
# With @continuum-boot off, continuum runs `systemctl --user disable
# tmux.service` on every load, which deletes a linked unit of that name.
[[ "$TMUX_PERSIST_UNIT" != tmux.service ]] || fail "unit must not be named tmux.service"
template="$ROOT/systemd/$TMUX_PERSIST_UNIT"
[[ -f "$template" ]] || fail "unit template missing: $template"
grep -q '^ExecStart=.*tmux new-session -d' "$template" || fail "unit does not start a tmux server"

# ── Stowed tmux.conf: the three silent-failure invariants ────
conf="$ROOT/stow/tmux/.config/tmux/tmux.conf"
code="$(grep -vE '^[[:space:]]*(#|$)' "$conf")"
tpm_line="$(grep -nE '^run .*tpm/tpm' <<< "$code" | cut -d: -f1 || true)"
[[ -n "$tpm_line" ]] || fail "tmux.conf does not run TPM"
# 1. TPM must run last: continuum appends its save hook to status-right, and
#    any later theme line that sets status-right silently wipes it.
[[ "$tpm_line" == "$(wc -l <<< "$code")" ]] || fail "TPM run is not the last command in tmux.conf"
last_status="$(grep -nE 'status-(right|left)[[:space:]]' <<< "$code" | tail -1 | cut -d: -f1 || true)"
((last_status < tpm_line)) || fail "status bar is themed after TPM runs (wipes continuum's hook)"
# 2. TPM's default plugin dir for an XDG config is the stowed repo dir.
pin_line="$(grep -nE "TMUX_PLUGIN_MANAGER_PATH '~/.tmux/plugins/'" <<< "$code" | cut -d: -f1 || true)"
[[ -n "$pin_line" ]] && ((pin_line < tpm_line)) || fail "plugin path not pinned to ~/.tmux/plugins before TPM runs"
for p in tpm tmux-resurrect tmux-continuum; do
  grep -qE "^set -g @plugin 'tmux-plugins/$p'" <<< "$code" || fail "tmux.conf does not declare $p"
done
grep -q "@continuum-restore 'on'" <<< "$code" || fail "continuum auto-restore not enabled"
grep -q tmux-claude-resurrect "$conf" && fail "tmux.conf still depends on the old tmux-claude-resurrect repo"

# ── Fresh install, with legacy units from tmux-claude-resurrect ──
mkdir -p "$unit_dir/default.target.wants"
ln -s /old/tmux-claude-resurrect/tmux-claude-resurrect.service "$unit_dir/tmux-claude-resurrect.service"
ln -s /old/tmux-claude-resurrect/tmux-claude-resurrect.service "$unit_dir/default.target.wants/tmux-claude-resurrect.service"
ln -s /old/tmux-claude-resurrect/tmux.service "$unit_dir/tmux.service"
ln -s /elsewhere/foo.service "$unit_dir/foo.service"
ln -s /elsewhere/foo.service "$unit_dir/default.target.wants/foo.service"

tmux_persist_present && fail "reported present before install"
install_tmux_persist || fail "install failed"
for p in tpm tmux-resurrect tmux-continuum; do
  [[ -d "$plugin_dir/$p" ]] || fail "plugin $p not installed"
done
[[ -f "$unit_file" && ! -L "$unit_file" ]] || fail "unit must be a copied regular file, not a link into the repo"
cmp -s "$template" "$unit_file" || fail "installed unit differs from the template"
called "^systemctl --user enable $TMUX_PERSIST_UNIT$" || fail "unit was not enabled"
called "^systemctl .*(start|stop|restart|--now)" && fail "unit must only be enabled: stopping kills every session"
for old in tmux-claude-resurrect.service default.target.wants/tmux-claude-resurrect.service tmux.service; do
  [[ -L "$unit_dir/$old" ]] && fail "legacy link not removed: $old"
done
[[ -L "$unit_dir/foo.service" && -L "$unit_dir/default.target.wants/foo.service" ]] \
  || fail "an unrelated user unit was removed"
[[ "$LINGER" == yes ]] || fail "linger not enabled (tmux would only start at login)"
called "^tmux source-file" && fail "reloaded tmux although no server was running"
tmux_persist_present || fail "not reported present after install"

# ── Idempotent re-run: nothing cloned again ──────────────────
# A tmux.service that is NOT the old repo's (continuum's own, or the user's)
# shares the legacy name and must survive the cleanup.
ln -s /elsewhere/tmux.service "$unit_dir/tmux.service"
: > "$calls"
install_tmux_persist || fail "re-run failed"
called "^git clone" && fail "plugins were cloned again on re-run"
[[ -L "$unit_dir/tmux.service" ]] || fail "removed a tmux.service that did not come from tmux-claude-resurrect"
tmux_persist_present || fail "not present after re-run"

# ── A drifted or linked unit is reported and repaired ────────
echo "# local drift" >> "$unit_file"
tmux_persist_present && fail "doctor accepted a drifted unit"
install_tmux_persist || fail "repair of drifted unit failed"
cmp -s "$template" "$unit_file" || fail "drifted unit was not replaced"
ln -sf "$template" "$unit_file"
tmux_persist_present && fail "doctor accepted a unit linked into the repo"
install_tmux_persist || fail "repair of linked unit failed"
[[ ! -L "$unit_file" ]] || fail "linked unit was not replaced by a copy"

# ── Running server: reload, then demand continuum's save hook ─
TMUX_RUNNING=1
: > "$calls"
install_tmux_persist || fail "install with a running server failed"
called "^tmux source-file $HOME/.config/tmux/tmux.conf$" || fail "running server was not reloaded"
STATUS_RIGHT="#[fg=blue] %H:%M"
tmux_persist_present && fail "doctor missed a wiped continuum save hook"
if install_tmux_persist; then fail "install accepted a server without the save hook"; fi
STATUS_RIGHT="${HOOK}#[fg=blue] %H:%M"
TMUX_RUNNING=0

# ── Clone failure propagates ─────────────────────────────────
rm -rf "$plugin_dir/tmux-continuum"
CLONE_FAILS=1
if install_tmux_persist; then fail "plugin clone failure was ignored"; fi
CLONE_FAILS=0

# ── Linger refused: warn, still succeed (tmux starts at login) ─
LINGER=no LINGER_LOCKED=1
install_tmux_persist || fail "linger refusal should only warn"
LINGER_LOCKED=0

# ── No systemd user manager (containers/CI): plugins only ────
rm -rf "$unit_dir"
SYSTEMD_UP=0
: > "$calls"
install_tmux_persist || fail "install without systemd should succeed with plugins only"
[[ ! -e "$unit_file" ]] || fail "unit installed without a systemd user manager"
tmux_persist_present || fail "plugins-only install not reported present without systemd"

echo "PASS: tmux-persist"
