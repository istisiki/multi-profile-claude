#!/usr/bin/env bash
# Put `multi-claude` on your PATH by symlinking it into a bin dir.
# Re-run any time; it just refreshes the symlink. Nothing else is changed.

set -euo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
SRC="$ROOT/bin/multi-claude"
chmod +x "$SRC"

# Prefer a dir already on PATH that we can write to without sudo.
for dir in "$HOME/.local/bin" "/usr/local/bin" "/opt/homebrew/bin"; do
  if printf '%s' ":$PATH:" | grep -q ":$dir:" && { [ -w "$dir" ] || mkdir -p "$dir" 2>/dev/null; }; then
    TARGET_DIR="$dir"; break
  fi
done
TARGET_DIR="${TARGET_DIR:-$HOME/.local/bin}"
mkdir -p "$TARGET_DIR"
ln -sf "$SRC" "$TARGET_DIR/multi-claude"

printf '✓ Linked multi-claude -> %s/multi-claude\n' "$TARGET_DIR"
case ":$PATH:" in
  *":$TARGET_DIR:"*) printf '  Ready to use: multi-claude help\n' ;;
  *) printf '  Add this to your shell rc, then restart your shell:\n    export PATH="%s:$PATH"\n' "$TARGET_DIR" ;;
esac
