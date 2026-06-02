#!/usr/bin/env bash
# Dependency-free test harness. Runs everything against a throwaway $HOME in a
# temp dir, so it can NEVER touch your real Claude install or shell config.

set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)

PASS=0; FAIL=0
check() {
  # check "description" "expected" "actual"
  if [ "$2" = "$3" ]; then
    PASS=$((PASS+1)); printf '  ✓ %s\n' "$1"
  else
    FAIL=$((FAIL+1)); printf '  ✗ %s\n     expected: [%s]\n     actual:   [%s]\n' "$1" "$2" "$3"
  fi
}
check_rc() {
  # check_rc "description" expected_exit actual_exit
  if [ "$2" = "$3" ]; then PASS=$((PASS+1)); printf '  ✓ %s\n' "$1"
  else FAIL=$((FAIL+1)); printf '  ✗ %s (exit expected %s got %s)\n' "$1" "$2" "$3"; fi
}

# ---- isolated environment -------------------------------------------------
SANDBOX=$(mktemp -d "${TMPDIR:-/tmp}/multi-claude-test.XXXXXX")
trap 'rm -rf "$SANDBOX"' EXIT
export HOME="$SANDBOX"
export SHELL="/bin/zsh"
export XDG_CONFIG_HOME="$SANDBOX/.config"

# shellcheck source=../lib/common.sh
. "$ROOT/lib/common.sh"
# shellcheck source=../lib/registry.sh
. "$ROOT/lib/registry.sh"
# shellcheck source=../lib/code.sh
. "$ROOT/lib/code.sh"

printf '\n— name handling —\n'
check "sanitize lowercases + hyphenates" "client-acme" "$(sanitize_name 'Client ACME')"
check "sanitize strips junk"             "work"        "$(sanitize_name '  @work!! ')"
check "sanitize collapses dashes"        "a-b"         "$(sanitize_name 'a---b')"

printf '\n— SAFETY: default-path guard —\n'
assert_not_default "$HOME/.claude" 2>/dev/null;                         check_rc "rejects ~/.claude" 1 $?
assert_not_default "$HOME/Library/Application Support/Claude" 2>/dev/null; check_rc "rejects default Desktop dir" 1 $?
assert_not_default "$HOME/.claude/" 2>/dev/null;                        check_rc "rejects trailing-slash variant" 1 $?
assert_not_default "$HOME/.claude-work" 2>/dev/null;                    check_rc "allows a profile dir" 0 $?

printf '\n— SAFETY: ~/.zshrc round-trip —\n'
RC="$HOME/.zshrc"
printf 'export FOO=1\nalias ll="ls -la"\n' > "$RC"
ORIG=$(cat "$RC")
add_code_alias "claude-work" "$HOME/.claude-work" > /dev/null
grep -q "claude-work" "$RC"; check_rc "alias present after add" 0 $?
grep -q 'export FOO=1' "$RC"; check_rc "user content preserved after add" 0 $?
add_code_alias "claude-personal" "$HOME/.claude-personal" > /dev/null
check "two managed aliases" "2" "$(list_managed_aliases | grep -c '^alias claude-')"
add_code_alias "claude-work" "$HOME/.claude-work" > /dev/null
check "re-adding same alias does not duplicate" "2" "$(list_managed_aliases | grep -c '^alias claude-')"
remove_code_alias "claude-work" > /dev/null
remove_code_alias "claude-personal" > /dev/null
check "rc byte-identical after add→remove cycle" "$ORIG" "$(cat "$RC")"

printf '\n— SAFETY: seeding copies config only —\n'
SRC="$HOME/.claude"; DST="$HOME/.claude-seeded"
mkdir -p "$SRC/skills" "$SRC/projects" "$SRC/sessions"
printf '{}' > "$SRC/settings.json"
printf 'hi' > "$SRC/CLAUDE.md"
printf 'secret-session' > "$SRC/history.jsonl"
printf 'proj' > "$SRC/projects/p.json"
seed_code_config "$SRC" "$DST" ; check_rc "seed returns success" 0 $?
[ -f "$DST/settings.json" ]; check_rc "seeds settings.json" 0 $?
[ -d "$DST/skills" ];        check_rc "seeds skills/" 0 $?
[ ! -e "$DST/history.jsonl" ]; check_rc "does NOT seed history.jsonl" 0 $?
[ ! -e "$DST/projects" ];      check_rc "does NOT seed projects/" 0 $?
[ ! -e "$DST/sessions" ];      check_rc "does NOT seed sessions/" 0 $?
[ -f "$SRC/history.jsonl" ];   check_rc "SOURCE history untouched" 0 $?

printf '\n— SAFETY: seeding refuses default target —\n'
seed_code_config "$SRC" "$HOME/.claude" 2>/dev/null; check_rc "seed into default refused" 1 $?

printf '\n— registry —\n'
reg_add "work" "both" "$HOME/.claude-work" "claude-work" "$HOME/data" "$HOME/app.app" "/Applications/Claude.app"
reg_add "personal" "code" "$HOME/.claude-personal" "claude-personal" "" "" ""
check "list returns both, sorted" $'personal\nwork' "$(reg_list)"
check "reg_get reads a field" "claude-work" "$(reg_get work code_alias)"
reg_exists work; check_rc "reg_exists true" 0 $?
reg_remove work
reg_exists work; check_rc "reg_exists false after remove" 1 $?
check "list has one left" "personal" "$(reg_list)"

printf '\n— supports N profiles (not just 2) —\n'
for p in a b c d e; do reg_add "$p" code "$HOME/.claude-$p" "claude-$p" "" "" ""; done
check "5+ profiles tracked" "6" "$(reg_list | wc -l | tr -d ' ')"

printf '\n========================================\n'
printf 'PASS: %s   FAIL: %s\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] || exit 1
