#!/usr/bin/env bash
# Shared helpers for the development-setup installers.
set -euo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/development-setup"
BACKUP_DIR="" # set by new_backup_dir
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

# Create this run's private backup directory on first use. Call it directly, not in
# $(...), so BACKUP_DIR is kept.
new_backup_dir() {
  [ -z "$BACKUP_DIR" ] || return 0
  (umask 077 && mkdir -p "$STATE_DIR/backups")
  BACKUP_DIR="$(mktemp -d "$STATE_DIR/backups/$(date +%Y%m%d-%H%M%S).XXXXXX")" ||
    die "cannot create a backup directory in $STATE_DIR/backups"
}

# Move whatever is at a path out of the way before linking over it.
# Symlinks into this repo are our own earlier links, so they need no backup.
backup_path() {
  local dest="$1" link=""
  [ -e "$dest" ] || [ -L "$dest" ] || return 0
  if [ -L "$dest" ]; then
    link="$(readlink -- "$dest")"
    case "$link" in
      "$REPO_ROOT"/*) return 0 ;;
    esac
  fi

  new_backup_dir
  local rel="${dest#"$HOME"/}"
  local target="$BACKUP_DIR/$rel"
  if [ -e "$target" ] || [ -L "$target" ]; then
    die "backup already exists: $target"
  fi
  mkdir -p "$(dirname -- "$target")"
  mv -- "$dest" "$target"
  # A relative link does not work from the backup, so record where it was.
  if [ -n "$link" ]; then printf '%s -> %s\n' "$dest" "$link" >>"$BACKUP_DIR/LINKS.txt"; fi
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
  # An identical regular file needs no backup.
  if [ -L "$dest" ] || [ ! -f "$dest" ] || ! cmp -s -- "$src" "$dest"; then
    backup_path "$dest"
  fi
  ln -sfn -- "$src" "$dest"
  log "Linked $dest -> $src"
}

link_dir() { link_file "$1" "$2"; }

# Print the files under SRC that profiles/MANIFEST lists, relative to SRC. Other
# files there belong to the user and must never be linked.
managed_files() {
  local prefix="${1#"$REPO_ROOT"/}/" line
  while IFS= read -r line; do
    case "$line" in
      "$prefix"*) printf '%s\n' "${line#"$prefix"}" ;;
    esac
  done <"$REPO_ROOT/profiles/MANIFEST"
}

# Link the managed files in SRC into a real directory at DEST, so a new file in DEST
# never lands in this repo. If DEST is a directory symlink from an older install,
# first replace it with a full copy, which keeps the user's own files.
link_files_into() {
  local src="$1" dest="$2" f
  if [ -L "$dest" ] && [ -d "$dest" ]; then
    "$REPO_ROOT/scripts/detach-profiles.sh" "$dest" || die "cannot detach $dest"
  elif [ -L "$dest" ]; then
    warn "$dest is a link to $(readlink -- "$dest"), which is not a directory; your own files there cannot be copied"
    backup_path "$dest"
    rm -f -- "$dest" # only a link into this repo is left here
  elif [ -e "$dest" ] && [ ! -d "$dest" ]; then
    backup_path "$dest"
  fi
  mkdir -p "$dest"
  while IFS= read -r -d '' f; do # drop our links to files the repo no longer has
    if [ ! -e "$f" ]; then
      case "$(readlink -- "$f")" in
        "$src"/*) rm -f -- "$f" ;;
      esac
    fi
  done < <(find "$dest" -type l -print0)
  while IFS= read -r f; do
    link_file "$src/$f" "$dest/$f"
  done < <(managed_files "$src")
}

# The caller's CLAUDE_CONFIG_DIR is ignored for the work profile. Say so, because it
# used to be honored.
note_ignored_config_dir() {
  if [ -z "${CLAUDE_WORK_CONFIG_DIR:-}" ] && [ -n "${CLAUDE_CONFIG_DIR:-}" ] &&
    [ "$CLAUDE_CONFIG_DIR" != "$WORK_CLAUDE_DIR" ]; then
    warn "Ignoring CLAUDE_CONFIG_DIR=$CLAUDE_CONFIG_DIR; the work profile is $WORK_CLAUDE_DIR. To use another directory, export CLAUDE_WORK_CONFIG_DIR in your shell profile."
  fi
}

# Claude Code can pin a marketplace to a commit only from CLAUDE_MIN_VERSION.
claude_supports_pins() {
  local version
  version="$(claude --version 2>/dev/null | grep -Eo '[0-9]+\.[0-9]+\.[0-9]+' | head -n 1)" || return 1
  [ -n "$version" ] &&
    [ "$(printf '%s\n%s\n' "$CLAUDE_MIN_VERSION" "$version" |
      sort -t. -k1,1n -k2,2n -k3,3n | head -n 1)" = "$CLAUDE_MIN_VERSION" ]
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
