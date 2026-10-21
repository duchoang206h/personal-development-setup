#!/usr/bin/env bash
# Shared helpers for the development-setup installers.
set -euo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/development-setup"
BACKUP_DIR="$STATE_DIR/backups/$(date +%Y%m%d-%H%M%S)"

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33mwarning:\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

have() { command -v "$1" >/dev/null 2>&1; }

require() {
  have "$1" || die "$1 is required but was not found on PATH"
}

# Move a real file or directory out of the way before linking over it.
# Symlinks are simply replaced; they are assumed to be our own prior links.
backup_path() {
  local dest="$1"
  [ -e "$dest" ] || [ -L "$dest" ] || return 0
  [ -L "$dest" ] && return 0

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
