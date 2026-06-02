# shellcheck shell=bash
# Shared helpers: logging, name handling, and the safety guards that keep
# the tool from ever touching your existing default Claude install.
#
# Everything here is deliberately dependency-free — only bash built-ins and
# tools that ship with macOS. Nothing reaches the network.

# ---- Logging --------------------------------------------------------------
# Colour only when stdout is a terminal, so piped/CI output stays clean.

if [ -t 1 ]; then
  _C_RESET=$'\033[0m'; _C_BOLD=$'\033[1m'; _C_DIM=$'\033[2m'
  _C_RED=$'\033[31m'; _C_GREEN=$'\033[32m'; _C_YELLOW=$'\033[33m'
  _C_BLUE=$'\033[34m'; _C_CYAN=$'\033[36m'
else
  _C_RESET=; _C_BOLD=; _C_DIM=; _C_RED=; _C_GREEN=; _C_YELLOW=; _C_BLUE=; _C_CYAN=
fi

ok()    { printf '%s\n' "${_C_GREEN}${_C_BOLD}✓${_C_RESET} $*"; }
warn()  { printf '%s\n' "${_C_YELLOW}${_C_BOLD}⚠${_C_RESET} $*"; }
err()   { printf '%s\n' "${_C_RED}${_C_BOLD}✗${_C_RESET} $*" >&2; }
info()  { printf '%s\n' "${_C_BLUE}ℹ${_C_RESET} $*"; }
step()  { printf '\n%s\n' "${_C_CYAN}${_C_BOLD}→ $*${_C_RESET}"; }
dim()   { printf '%s' "${_C_DIM}$*${_C_RESET}"; }

header() {
  local msg="$1" bar
  bar=$(printf '%*s' "$(( ${#msg} + 4 < 60 ? ${#msg} + 4 : 60 ))" '' | tr ' ' '-')
  printf '\n%s\n  %s\n%s\n\n' "${_C_DIM}${bar}${_C_RESET}" "${_C_BOLD}${msg}${_C_RESET}" "${_C_DIM}${bar}${_C_RESET}"
}

# ---- Paths ----------------------------------------------------------------

expand_home() {
  # Resolve a leading ~ so users can type "~/foo".
  case "$1" in
    "~")   printf '%s' "$HOME" ;;
    "~/"*) printf '%s' "$HOME/${1#\~/}" ;;
    *)     printf '%s' "$1" ;;
  esac
}

tildify() {
  # The reverse, for display.
  case "$1" in
    "$HOME"/*) printf '~%s' "${1#"$HOME"}" ;;
    "$HOME")   printf '~' ;;
    *)         printf '%s' "$1" ;;
  esac
}

_normpath() {
  # Strip a single trailing slash so "/a/b" and "/a/b/" compare equal.
  local p="$1"
  [ "$p" != "/" ] && p="${p%/}"
  printf '%s' "$p"
}

# ---- The default Claude locations we must never disturb -------------------

DEFAULT_CODE_DIR="$HOME/.claude"
DEFAULT_DESKTOP_DATA="$HOME/Library/Application Support/Claude"

assert_not_default() {
  # The core safety guard. Refuses to proceed if the given path is one of the
  # user's existing default Claude directories. Every create/seed/remove that
  # targets a directory must pass through here first.
  local target d1 d2
  target=$(_normpath "$(expand_home "$1")")
  d1=$(_normpath "$DEFAULT_CODE_DIR")
  d2=$(_normpath "$DEFAULT_DESKTOP_DATA")
  if [ "$target" = "$d1" ] || [ "$target" = "$d2" ]; then
    err "Refusing to touch your default Claude location: $target"
    err "This tool never modifies your existing account. Pick a different path."
    return 1
  fi
  return 0
}

# ---- Names ----------------------------------------------------------------

sanitize_name() {
  # A profile name flows into directory names, an .app name, and a shell
  # alias, so we keep it to a conservative [a-z0-9-] set.
  printf '%s' "$1" \
    | tr '[:upper:]' '[:lower:]' \
    | sed -E 's/[^a-z0-9-]+/-/g; s/^-+//; s/-+$//; s/-{2,}/-/g'
}

title_case() {
  # "work" -> "Work", "client-acme" -> "Client Acme". Used for the .app name.
  printf '%s' "$1" | sed -E 's/(^|-)([a-z])/\1\u\2/g; s/-/ /g'
}

# ---- Prompts --------------------------------------------------------------

confirm() {
  # confirm "Question?" [default:Y|N]  -> returns 0 for yes, 1 for no.
  local prompt="$1" def="${2:-N}" reply hint
  case "$def" in Y|y) hint="[Y/n]" ;; *) hint="[y/N]" ;; esac
  printf '%s %s ' "$prompt" "$hint" > /dev/tty
  read -r reply < /dev/tty || reply=""
  [ -z "$reply" ] && reply="$def"
  case "$reply" in Y|y|yes|YES) return 0 ;; *) return 1 ;; esac
}
