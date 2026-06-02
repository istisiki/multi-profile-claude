# shellcheck shell=bash
# Claude Code profiles.
#
# Mechanism: Claude Code reads all of its state from $CLAUDE_CONFIG_DIR
# (default ~/.claude). Point it somewhere else and you get a fully isolated
# profile — separate login, history, MCP config, plugins. We give each
# profile its own dir and a `claude-<name>` shell alias that sets the var.
#
# Auth note: Claude Code keeps its login in the macOS Keychain, keyed by the
# config dir. A brand-new config dir is therefore already logged out, so
# seeding config into it never carries your current login across. That is
# what makes genuinely separate accounts possible.

BLOCK_START="# >>> multi-claude >>>"
BLOCK_END="# <<< multi-claude <<<"

# Config items that are safe and useful to seed into a new profile. We copy
# ONLY these — never projects/, sessions/, history.jsonl, file-history/, or
# anything else that is per-account state. The source is only ever read.
SEED_ITEMS=(settings.json CLAUDE.md skills plugins hooks .mcp.json mcp.json statusline-p10k.sh)

rc_path() {
  # Which rc file the alias goes in. We support zsh (the macOS default),
  # bash, and fish; otherwise fall back to ~/.profile.
  case "${SHELL##*/}" in
    bash) printf '%s' "$HOME/.bash_profile" ;;
    fish) printf '%s' "$HOME/.config/fish/config.fish" ;;
    *)    printf '%s' "$HOME/.zshrc" ;;
  esac
}

build_alias_line() {
  # build_alias_line alias_name config_dir
  if [ "${SHELL##*/}" = "fish" ]; then
    printf 'function %s; CLAUDE_CONFIG_DIR="%s" claude $argv; end' "$1" "$2"
  else
    printf "alias %s='CLAUDE_CONFIG_DIR=\"%s\" claude'" "$1" "$2"
  fi
}

backup_rc() {
  # Copy the rc file aside before our first edit, so the user always has the
  # pre-multi-claude version. Done once per timestamp.
  local rc="$1"
  [ -f "$rc" ] || return 0
  local dest="$rc.multi-claude-backup-$(date +%Y%m%d-%H%M%S)"
  [ -f "$dest" ] || cp "$rc" "$dest"
  printf '%s' "$dest"
}

_strip_block() {
  # Print the rc file with our managed block removed. awk drops everything
  # between the markers, inclusive. Command substitution then trims trailing
  # blank lines — so an add-then-remove cycle restores the original content.
  local rc="$1"
  [ -f "$rc" ] || return 0
  awk -v s="$BLOCK_START" -v e="$BLOCK_END" '
    $0==s {inb=1}
    !inb  {print}
    $0==e {inb=0}
  ' "$rc"
}

list_managed_aliases() {
  # Print the full alias/function lines currently inside our block.
  local rc; rc=$(rc_path)
  [ -f "$rc" ] || return 0
  awk -v s="$BLOCK_START" -v e="$BLOCK_END" '
    $0==e {inb=0}
    inb && ($0 ~ /^alias / || $0 ~ /^function /) {print}
    $0==s {inb=1}
  ' "$rc"
}

write_aliases() {
  # write_aliases line1 [line2 ...]  -> rewrite the managed block with exactly
  # these lines (or remove the block entirely if none are given). Content
  # outside the markers is preserved.
  local rc; rc=$(rc_path)
  local body; body=$(_strip_block "$rc")
  local tmp="$rc.multi-claude.tmp"

  {
    if [ -n "$body" ]; then printf '%s\n' "$body"; fi
    if [ "$#" -gt 0 ]; then
      [ -n "$body" ] && printf '\n'
      printf '%s\n' "$BLOCK_START"
      printf '%s\n' "# Managed by multi-claude. Lines inside this block are regenerated;"
      printf '%s\n' "# run \`multi-claude list\` to see your profiles."
      printf '\n'
      printf '%s\n' "$@"
      printf '%s\n' "$BLOCK_END"
    fi
  } > "$tmp"
  mv "$tmp" "$rc"
  printf '%s' "$rc"
}

add_code_alias() {
  # add_code_alias alias_name config_dir
  local alias_name="$1" config_dir="$2" rc
  rc=$(rc_path)
  backup_rc "$rc" > /dev/null
  # Rebuild the block: keep every existing managed line except one with the
  # same alias name, then add ours. Sorted for stable, duplicate-free output.
  local kept=() line existing_name new_line
  while IFS= read -r line; do
    [ -z "$line" ] && continue
    existing_name=$(printf '%s' "$line" | sed -E 's/^alias[[:space:]]+([^=[:space:]]+)=.*/\1/; s/^function[[:space:]]+([^;[:space:]]+);.*/\1/')
    [ "$existing_name" = "$alias_name" ] && continue
    kept+=("$line")
  done < <(list_managed_aliases)
  new_line=$(build_alias_line "$alias_name" "$config_dir")
  kept+=("$new_line")
  local sorted=()
  while IFS= read -r line; do sorted+=("$line"); done < <(printf '%s\n' "${kept[@]}" | sort)
  write_aliases "${sorted[@]}"
}

remove_code_alias() {
  # remove_code_alias alias_name
  local alias_name="$1" rc kept=() line existing_name
  rc=$(rc_path)
  backup_rc "$rc" > /dev/null
  while IFS= read -r line; do
    [ -z "$line" ] && continue
    existing_name=$(printf '%s' "$line" | sed -E 's/^alias[[:space:]]+([^=[:space:]]+)=.*/\1/; s/^function[[:space:]]+([^;[:space:]]+);.*/\1/')
    [ "$existing_name" = "$alias_name" ] && continue
    kept+=("$line")
  done < <(list_managed_aliases)
  if [ "${#kept[@]}" -gt 0 ]; then
    write_aliases "${kept[@]}"
  else
    write_aliases
  fi
}

seed_code_config() {
  # seed_code_config src_dir dst_dir  -> copy allowlisted config items only.
  # Source is read-only; dst is guarded against the default location.
  local src="$1" dst="$2" item
  assert_not_default "$dst" || return 1
  mkdir -p "$dst"
  for item in "${SEED_ITEMS[@]}"; do
    [ -e "$src/$item" ] && cp -R "$src/$item" "$dst/"
  done
  return 0
}

ensure_code_dir() {
  # Create the profile's config dir. If it already exists we leave it alone.
  # Optionally seed config from the user's existing ~/.claude (read-only).
  local config_dir="$1" seed="$2"
  assert_not_default "$config_dir" || return 1
  if [ -d "$config_dir" ]; then
    return 2   # already existed; signal caller to warn
  fi
  if [ "$seed" = "yes" ] && [ -d "$DEFAULT_CODE_DIR" ]; then
    seed_code_config "$DEFAULT_CODE_DIR" "$config_dir" || return 1
  else
    mkdir -p "$config_dir"
  fi
  return 0
}
