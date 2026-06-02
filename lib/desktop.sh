# shellcheck shell=bash
# Claude Desktop profiles.
#
# Mechanism: Claude Desktop is an Electron app, so it honours Chromium's
# --user-data-dir flag. Point it at a per-profile folder and that profile
# has its own login, chats, MCP connectors, and settings. We build a small
# clickable .app launcher (via osacompile, which ships with macOS) so each
# profile gets a real Dock icon instead of a terminal command.
#
# We never copy the default Desktop data into a new profile — that would
# carry the logged-in session and start the new profile on the wrong
# account. New profiles start clean and you sign in once.

PLIST_BUDDY="/usr/libexec/PlistBuddy"

CLAUDE_APP_CANDIDATES=(
  "/Applications/Claude.app"
  "$HOME/Applications/Claude.app"
)

find_claude_app() {
  local c
  for c in "${CLAUDE_APP_CANDIDATES[@]}"; do
    [ -e "$c" ] && { printf '%s' "$c"; return 0; }
  done
  return 1
}

default_desktop_data_for() { printf '%s/Library/Application Support/Claude-%s' "$HOME" "$(title_case "$1" | tr ' ' '-')"; }
default_app_path_for()     { printf '%s/Applications/Claude %s.app' "$HOME" "$(title_case "$1")"; }

_esc_sq() {
  # Escape single quotes for embedding inside a single-quoted shell string:
  # ' becomes '\'' . Paths with spaces are fine; the surrounding quotes
  # handle those.
  printf '%s' "${1//\'/\'\\\'\'}"
}

build_launch_applescript() {
  # build_launch_applescript claude_app_path data_dir
  local app data
  app=$(_esc_sq "$1")
  data=$(_esc_sq "$2")
  printf "do shell script \"open -n -a '%s' --args --user-data-dir='%s' > /dev/null 2>&1 &\"" "$app" "$data"
}

set_bundle_id() {
  # Give each launcher a unique CFBundleIdentifier. Without this, multiple
  # osacompile'd apps share com.apple.ScriptEditor.id.applet and LaunchServices
  # confuses them, so Dock clicks stop resolving to the right profile.
  local app="$1" id="$2" plist="$1/Contents/Info.plist"
  [ -f "$plist" ] || return 1
  "$PLIST_BUDDY" -c "Set :CFBundleIdentifier $id" "$plist" 2>/dev/null \
    || "$PLIST_BUDDY" -c "Add :CFBundleIdentifier string $id" "$plist" 2>/dev/null \
    || return 1
}

strip_quarantine() {
  /usr/bin/xattr -dr com.apple.quarantine "$1" 2>/dev/null || true
}

copy_icon() {
  # Copy Claude.app's .icns onto our launcher so it looks like Claude.
  local app="$1" claude_app="$2"
  local src_res="$claude_app/Contents/Resources"
  local dst_icns="$app/Contents/Resources/applet.icns"
  [ -d "$src_res" ] || return 1
  [ -f "$dst_icns" ] || return 1
  local icns
  icns=$(find "$src_res" -maxdepth 1 -iname '*.icns' | head -1)
  [ -n "$icns" ] || return 1
  cp "$icns" "$dst_icns"
  /usr/bin/touch "$app" 2>/dev/null || true
}

compile_app() {
  # compile_app name data_dir app_path claude_app_path
  local name="$1" data_dir="$2" app_path="$3" claude_app="$4"
  local script tmp
  script=$(build_launch_applescript "$claude_app" "$data_dir")
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/multi-claude.XXXXXX")
  printf '%s\n' "$script" > "$tmp/launcher.applescript"
  mkdir -p "$(dirname "$app_path")"
  [ -e "$app_path" ] && rm -rf "$app_path"
  /usr/bin/osacompile -o "$app_path" "$tmp/launcher.applescript"
  set_bundle_id "$app_path" "com.multi-claude.$(sanitize_name "$name")" || true
  rm -rf "$tmp"
  printf '%s' "$app_path"
}

setup_desktop() {
  # setup_desktop name data_dir app_path claude_app apply_icon
  local name="$1" data_dir="$2" app_path="$3" claude_app="$4" apply_icon="$5"
  assert_not_default "$data_dir" || return 1

  step "Creating Claude Desktop profile \"$name\""
  info "Data folder:  $(tildify "$data_dir")"
  info "Launcher app: $(tildify "$app_path")"

  mkdir -p "$data_dir"
  ok "Data folder ready."

  compile_app "$name" "$data_dir" "$app_path" "$claude_app" > /dev/null
  ok "Launcher .app compiled."

  if [ "$apply_icon" = "yes" ]; then
    if copy_icon "$app_path" "$claude_app"; then
      ok "Claude icon applied to launcher."
    else
      warn "Could not copy a Claude icon; default applet icon left in place."
    fi
  fi
}
