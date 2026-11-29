#!/usr/bin/env bash
# Install the work Claude Code profile into an isolated config directory.
set -euo pipefail
# shellcheck source=scripts/lib.sh
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib.sh"
# shellcheck source=scripts/versions.sh
source "$REPO_ROOT/scripts/versions.sh"

PROFILE="$REPO_ROOT/profiles/claude-work"
CLAUDE_DIR="$WORK_CLAUDE_DIR"
BIN="$HOME/.local/bin"
INSTALL_PLUGINS="${INSTALL_PLUGINS:-1}"

check_target_platform
require git
require python3
[ -f "$PROFILE/settings.json" ] || die "missing $PROFILE/settings.json"
note_ignored_config_dir

# Check the settings before changing anything.
SETTINGS="$CLAUDE_DIR/settings.json"
SYNC="$REPO_ROOT/scripts/sync-settings.py"
if git -C "$REPO_ROOT" rev-parse --git-dir >/dev/null 2>&1 &&
  ! git -C "$REPO_ROOT" diff --quiet HEAD -- profiles/claude-work/settings.json; then
  die "profiles/claude-work/settings.json has uncommitted changes. They may be your live settings, and installing would make them required. Nothing was changed. Do not stash, discard, or commit them; follow \"Before you pull\" in docs/work-claude.md."
fi
"$SYNC" validate "$PROFILE/settings.json" "$SETTINGS" ||
  die "Fix $SETTINGS, then re-run. Nothing was changed."

mkdir -p "$CLAUDE_DIR" "$BIN" "$CLAUDE_DIR/skills"

link_file "$PROFILE/CLAUDE.md" "$CLAUDE_DIR/CLAUDE.md"
link_files_into "$PROFILE/agents" "$CLAUDE_DIR/agents"
link_files_into "$PROFILE/commands" "$CLAUDE_DIR/commands"
for skill in "$PROFILE"/skills/*/; do
  if [ -f "$skill/SKILL.md" ]; then
    link_dir "${skill%/}" "$CLAUDE_DIR/skills/$(basename -- "$skill")"
  fi
done

# Claude Code writes to settings.json, so merge into a private copy instead of
# linking it to this repo.
if ! "$SYNC" check "$PROFILE/settings.json" "$SETTINGS"; then
  if [ -e "$SETTINGS" ]; then
    new_backup_dir
    (umask 077 && cp -L -- "$SETTINGS" "$BACKUP_DIR/work-settings.json")
    cmp -s -- "$SETTINGS" "$BACKUP_DIR/work-settings.json" || die "cannot back up $SETTINGS"
    log "Backed up $SETTINGS -> $BACKUP_DIR/work-settings.json"
  fi
  "$SYNC" apply "$PROFILE/settings.json" "$SETTINGS"
  log "Merged required settings into $SETTINGS"
fi
link_dir "$REPO_ROOT/shared/skills/stow" "$CLAUDE_DIR/skills/stow"
link_dir "$REPO_ROOT/shared/skills/redshift-guide" "$CLAUDE_DIR/skills/redshift-guide"

install_launcher "$REPO_ROOT/scripts/shell/claude-work" "$BIN/claude-work"
install_launcher "$REPO_ROOT/scripts/shell/fm-work" "$BIN/fm-work"

path_note
log "Work Claude profile installed at $CLAUDE_DIR"
if [ "$CLAUDE_DIR" != "$HOME/.claude-work" ]; then
  warn "This choice is not saved. Add this to your shell profile, or claude-work and fm-work will use ~/.claude-work:"
  warn "  export CLAUDE_WORK_CONFIG_DIR=$(printf '%q' "$CLAUDE_DIR")"
fi

if ! have claude; then
  warn "claude is not on PATH. Install Claude Code, then re-run: ./install.sh work"
  warn "The profile files are in place; plugins and sign-in still need Claude Code."
  exit 0
fi

if [ "$INSTALL_PLUGINS" != "1" ]; then
  warn "Skipping plugin installation because INSTALL_PLUGINS=$INSTALL_PLUGINS"
  exit 0
fi

export CLAUDE_CONFIG_DIR="$CLAUDE_DIR"

PLUGIN_FAILURES=0
plugin_failed() {
  warn "$*"
  PLUGIN_FAILURES=$((PLUGIN_FAILURES + 1))
}

install_plugin() {
  local plugin="$1" marketplace="$2"
  log "Installing Claude plugin: $plugin@$marketplace"
  if ! claude plugin install "$plugin@$marketplace" --scope user; then
    plugin_failed "Could not install $plugin@$marketplace"
    warn "Try manually: CLAUDE_CONFIG_DIR=$CLAUDE_DIR claude plugin install $plugin@$marketplace"
  fi
}

# The official marketplace is normally registered on first interactive launch.
claude plugin marketplace add anthropics/claude-plugins-official >/dev/null 2>&1 || true
install_plugin superpowers claude-plugins-official

# Backend (Python) plugins from the official marketplace.
install_plugin pyright-lsp claude-plugins-official
install_plugin security-guidance claude-plugins-official
if ! have pyright-langserver; then
  warn "pyright-lsp needs pyright on PATH: npm i -g pyright (or pip install pyright)"
fi

# Airflow skills (authoring, testing, debugging, 2->3 migration, lineage).
claude plugin marketplace add astronomer/agents >/dev/null 2>&1 || true
install_plugin astronomer-data astronomer

# pstack's Claude Code version comes from Cursor's plugin marketplace.
# install_pinned REPO REF MARKETPLACE PLUGIN...
# settings.json holds the same pins. Without them, Claude Code rejects a pinned source
# when the marketplace already exists unpinned. "plugin install" leaves an existing
# version alone, so "plugin update" moves it to the pin, even if that is older.
install_pinned() {
  local repo="$1" ref="$2" marketplace="$3" plugin status
  shift 3
  if ! claude plugin marketplace add "$repo@$ref"; then
    plugin_failed "Could not pin $marketplace to $ref; not installing or updating: $*"
    return 0
  fi
  for plugin in "$@"; do
    install_plugin "$plugin" "$marketplace"
    claude plugin update "$plugin@$marketplace" --scope user ||
      plugin_failed "Could not move $plugin@$marketplace to its pinned version"
    status=0
    "$REPO_ROOT/scripts/check-plugin.py" "$CLAUDE_DIR" "$plugin@$marketplace" "$ref" || status=$?
    case "$status" in
      0) ;;
      5) warn "$plugin@$marketplace is at its pin but turned off" ;;
      *) plugin_failed "$plugin@$marketplace is not confirmed at its pin ($ref)" ;;
    esac
  done
}
if claude_supports_pins; then
  install_pinned cursor/plugins "$PSTACK_REF" cursor-plugins pstack
  install_pinned trailofbits/skills "$TRAILOFBITS_REF" trailofbits \
    property-based-testing differential-review
else
  plugin_failed "Pinned plugins need Claude Code $CLAUDE_MIN_VERSION or later; not installing or updating pstack, property-based-testing, or differential-review"
fi

if [ "$PLUGIN_FAILURES" -gt 0 ]; then
  die "The profile files are installed, but $PLUGIN_FAILURES plugin problem(s) need attention (see the warnings above). Older plugin versions may still be in use. Fix the problems and re-run, or use INSTALL_PLUGINS=0 if plugins are not allowed."
fi
log "Plugins are installed for the work profile. Run claude-work to sign in."
