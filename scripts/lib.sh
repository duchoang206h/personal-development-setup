#!/usr/bin/env bash
# Shared helpers for the development-setup installers.
set -euo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/development-setup"
BACKUP_DIR="$STATE_DIR/backups/$(date +%Y%m%d-%H%M%S)"
# Work profile location. This deliberately ignores the caller's CLAUDE_CONFIG_DIR,
# which may point at another profile.
# shellcheck disable=SC2034  # used by scripts that source this file
WORK_CLAUDE_DIR="${CLAUDE_WORK_CONFIG_DIR:-$HOME/.claude-work}"

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33mwarning:\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

have() { command -v "$1" >/dev/null 2>&1; }

require() {
  have "$1" || die "$1 is required but was not found on PATH"
}

# Move whatever is at a path out of the way before linking over it.
# Symlinks into this repo are our own earlier links, so they need no backup.
backup_path() {
  local dest="$1"
  [ -e "$dest" ] || [ -L "$dest" ] || return 0
  if [ -L "$dest" ]; then
    case "$(readlink -- "$dest")" in
      "$REPO_ROOT"/*) return 0 ;;
    esac
  fi

  local rel="${dest#"$HOME"/}"
  local target="$BACKUP_DIR/$rel"
  mkdir -p "$(dirname -- "$target")"
  mv -- "$dest" "$target"
  warn "Backed up $dest -> $target"
}

link_file() {
  local src="$1" dest="$2"
  [ -e "$src" ] || die "link source missing: $src"
  mkdir -p "$(dirname -- "$dest")"
  if [ -L "$dest" ] && [ "$(readlink -f -- "$dest")" = "$(readlink -f -- "$src")" ]; then
    log "Already linked: $dest"
    return 0
  fi
  backup_path "$dest"
  ln -sfn -- "$src" "$dest"
  log "Linked $dest -> $src"
}

link_dir() { link_file "$1" "$2"; }

# Link each SRC/*.md into a real directory at DEST, so a new file in DEST never
# lands in this repo. Also replaces the directory symlink older installs made.
link_files_into() {
  local src="$1" dest="$2" f
  if [ -L "$dest" ]; then
    backup_path "$dest"
    rm -f -- "$dest"
  fi
  mkdir -p "$dest"
  for f in "$dest"/*.md; do # drop our links to files the repo no longer has
    if [ -L "$f" ] && [ ! -e "$f" ]; then
      case "$(readlink -- "$f")" in
        "$src"/*) rm -f -- "$f" ;;
      esac
    fi
  done
  for f in "$src"/*.md; do
    if [ -e "$f" ]; then link_file "$f" "$dest/$(basename -- "$f")"; fi
  done
}

install_launcher() {
  local src="$1" dest="$2"
  [ -f "$src" ] || die "launcher missing: $src"
  chmod +x "$src"
  link_file "$src" "$dest"
}

check_target_platform() {
  case "$(uname -s)" in
    Linux|Darwin) ;;
    *) warn "Unsupported platform $(uname -s); scripts are written for Linux/macOS" ;;
  esac
}

path_note() {
  case ":$PATH:" in
    *":$HOME/.local/bin:"*) ;;
    *) warn "$HOME/.local/bin is not on PATH; add it to your shell profile" ;;
  esac
}
