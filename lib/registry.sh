# shellcheck shell=bash
# Profile registry.
#
# We remember the profiles you've created so `list`, `status`, and `remove`
# don't have to scrape the filesystem. Each profile is one small KEY=VALUE
# file under ~/.config/multi-claude/profiles/<name>.env — human-readable and
# editable, and parseable without jq.

REG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/multi-claude"
REG_PROFILES="$REG_DIR/profiles"

reg_path() { printf '%s/%s.env' "$REG_PROFILES" "$1"; }

reg_exists() { [ -f "$(reg_path "$1")" ]; }

reg_add() {
  # reg_add name type code_dir code_alias desktop_data desktop_app claude_app
  mkdir -p "$REG_PROFILES"
  local f; f=$(reg_path "$1")
  {
    printf 'name=%s\n' "$1"
    printf 'type=%s\n' "$2"
    printf 'code_dir=%s\n' "$3"
    printf 'code_alias=%s\n' "$4"
    printf 'desktop_data=%s\n' "$5"
    printf 'desktop_app=%s\n' "$6"
    printf 'claude_app=%s\n' "$7"
    printf 'created=%s\n' "$(date +%Y-%m-%d)"
  } > "$f"
}

reg_get() {
  # reg_get name key  -> prints the value, empty if unset.
  local f; f=$(reg_path "$1")
  [ -f "$f" ] || return 0
  sed -n "s/^$2=//p" "$f"
}

reg_list() {
  # Prints one profile name per line, sorted.
  [ -d "$REG_PROFILES" ] || return 0
  local f n
  for f in "$REG_PROFILES"/*.env; do
    [ -e "$f" ] || continue
    n=$(basename "$f" .env)
    printf '%s\n' "$n"
  done | sort
}

reg_remove() {
  rm -f "$(reg_path "$1")"
}
