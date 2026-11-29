#!/usr/bin/env bash
# Replace profile paths that are symlinks with private copies of their contents.
# Older installs linked these paths into the repo. Run this before pulling, stashing,
# or switching branches, so Git cannot change or remove live settings and files.
#
# usage: detach-profiles.sh [PATH...]
# With no PATH, it handles the work settings, agents, and commands, and the OpenCode
# agents and commands. It is self-contained, so it can run from any checkout or
# a single copied file. It never changes what a link points to. It saves and checks
# every copy before it replaces the first link.
set -euo pipefail
umask 077

die() { printf 'error: %s\n' "$*" >&2; exit 1; }

# Directory contents need a trailing "/." because PATH itself may be a symlink.
contents() { if [ -d "$1" ]; then printf '%s/.' "$1"; else printf '%s' "$1"; fi; }
same() { diff -r "$(contents "$1")" "$(contents "$2")" >/dev/null; }
copy() { # copy FROM TO, following links so the copy depends on nothing else
  if [ -d "$1" ]; then mkdir "$2" && cp -RLp "$1/." "$2/"; else cp -Lp "$1" "$2"; fi
}

if [ "$#" -eq 0 ]; then
  work="${CLAUDE_WORK_CONFIG_DIR:-$HOME/.claude-work}"
  opencode="${XDG_CONFIG_HOME:-$HOME/.config}/opencode"
  set -- "$work/settings.json" "$work/agents" "$work/commands" \
    "$opencode/agents" "$opencode/commands"
fi

found=0
for path in "$@"; do
  [ -L "$path" ] || continue
  if [ ! -f "$path" ] && [ ! -d "$path" ]; then
    die "$path is a broken or unsupported link ($(readlink "$path")); nothing was changed"
  fi
  found=1
done
if [ "$found" -eq 0 ]; then
  echo "Nothing to detach: none of these paths is a symlink."
  exit 0
fi

backups="${XDG_STATE_HOME:-$HOME/.local/state}/development-setup/backups"
mkdir -p "$backups"
backup="$(mktemp -d "$backups/detach-$(date +%Y%m%d-%H%M%S).XXXXXX")" || die "cannot create a backup directory"
[ -d "$backup" ] || die "cannot create a backup directory"

n=0
for path in "$@"; do
  n=$((n + 1))
  [ -L "$path" ] || continue
  copy "$path" "$backup/$n" || die "cannot copy $path; no links were changed"
  same "$path" "$backup/$n" || die "the copy of $path does not match; no links were changed"
  printf '%s\t%s -> %s\n' "$n" "$path" "$(readlink "$path")" >>"$backup/SOURCES.txt"
done

n=0
for path in "$@"; do
  n=$((n + 1))
  [ -L "$path" ] || continue
  target="$(readlink "$path")"
  stage="$(mktemp -d "$(dirname "$path")/.detach.XXXXXX")" || die "cannot write next to $path (backup: $backup)"
  [ -d "$stage" ] || die "cannot write next to $path (backup: $backup)"
  copy "$backup/$n" "$stage/new" || die "cannot prepare $path (backup: $backup)"
  same "$path" "$stage/new" || die "$path changed while it was being copied; close your agents and try again (backup: $backup)"
  if [ -d "$stage/new" ]; then
    rm -f "$path" # a symlink, checked above
    if ! mv "$stage/new" "$path"; then
      ln -s "$target" "$path" || true
      die "cannot replace $path; put its link back if it is missing (backup: $backup)"
    fi
  else
    chmod 600 "$stage/new"
    mv -f "$stage/new" "$path" || die "cannot replace $path (backup: $backup)"
  fi
  rmdir "$stage"
  echo "Detached $path (was a link to $target)"
done
echo "Backup: $backup (SOURCES.txt lists the original paths)"
