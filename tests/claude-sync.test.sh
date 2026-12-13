#!/usr/bin/env bash
# Verify the credential guard without touching the real ~/.claude or repo.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/home"
mkdir -p "$tmp/repo/scripts" "$HOME/.claude/hooks" "$tmp/bin"
cp "$ROOT/scripts/claude-sync.sh" "$tmp/repo/scripts/claude-sync.sh"
script="$tmp/repo/scripts/claude-sync.sh"
printf '{}\n' > "$HOME/.claude/settings.json"

bash "$script" backup > "$tmp/output" 2>&1
[[ -f "$tmp/repo/claude/settings.json" ]] || {
  echo 'FAIL: clean backup' >&2
  exit 1
}

# Many entries exercise the old find | grep -q pipefail race.
for i in {1..400}; do : > "$HOME/.claude/hooks/file-$i"; done
printf 'test placeholder\n' > "$HOME/.claude/hooks/.credentials.json"
if bash "$script" backup > "$tmp/output" 2>&1; then
  echo 'FAIL: backup accepted credentials' >&2
  exit 1
fi
grep -q 'Refusing to proceed: credential file found' "$tmp/output"

if bash "$script" restore --no-plugins > "$tmp/output" 2>&1; then
  echo 'FAIL: restore accepted credentials' >&2
  exit 1
fi
grep -q 'Refusing to proceed: credential file found' "$tmp/output"

rm "$HOME/.claude/hooks/.credentials.json"
printf '#!/usr/bin/env bash\nexit 1\n' > "$tmp/bin/find"
chmod +x "$tmp/bin/find"
if PATH="$tmp/bin:$PATH" bash "$script" backup > "$tmp/output" 2>&1; then
  echo 'FAIL: backup accepted a failed credential scan' >&2
  exit 1
fi
grep -q 'Could not check for credential files' "$tmp/output"

echo 'PASS: Claude sync credential guard'
