#!/usr/bin/env bash
# Install the work Claude Code profile into an isolated config directory.
set -euo pipefail
# shellcheck source=scripts/lib.sh
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

PROFILE="$REPO_ROOT/profiles/claude-work"
CLAUDE_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude-work}"
BIN="$HOME/.local/bin"
INSTALL_PLUGINS="${INSTALL_PLUGINS:-1}"

check_target_platform
require git
[ -f "$PROFILE/settings.json" ] || die "missing $PROFILE/settings.json"

mkdir -p "$CLAUDE_DIR" "$BIN" "$CLAUDE_DIR/skills"

link_file "$PROFILE/CLAUDE.md" "$CLAUDE_DIR/CLAUDE.md"
link_file "$PROFILE/settings.json" "$CLAUDE_DIR/settings.json"
link_dir "$PROFILE/agents" "$CLAUDE_DIR/agents"
link_dir "$PROFILE/commands" "$CLAUDE_DIR/commands"
link_dir "$REPO_ROOT/shared/skills/stow" "$CLAUDE_DIR/skills/stow"
link_dir "$REPO_ROOT/shared/skills/redshift-guide" "$CLAUDE_DIR/skills/redshift-guide"

install_launcher "$REPO_ROOT/scripts/shell/claude-work" "$BIN/claude-work"
install_launcher "$REPO_ROOT/scripts/shell/fm-work" "$BIN/fm-work"

path_note
log "Work Claude profile installed at $CLAUDE_DIR"
log "The wrapper claude-work sets CLAUDE_CONFIG_DIR=$CLAUDE_DIR"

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

install_plugin() {
  local plugin="$1" marketplace="$2"
  log "Installing Claude plugin: $plugin@$marketplace"
  if ! claude plugin install "$plugin@$marketplace" --scope user; then
    warn "Could not install $plugin@$marketplace"
    warn "Try manually: CLAUDE_CONFIG_DIR=$CLAUDE_DIR claude plugin install $plugin@$marketplace"
  fi
}

# The official marketplace is normally registered on first interactive launch.
claude plugin marketplace add anthropics/claude-plugins-official >/dev/null 2>&1 || true
install_plugin superpowers claude-plugins-official

# Backend (Python) plugins from the official marketplace.
install_plugin pyright-lsp claude-plugins-official
install_plugin security-guidance claude-plugins-official
install_plugin pr-review-toolkit claude-plugins-official
if ! have pyright-langserver; then
  warn "pyright-lsp needs pyright on PATH: npm i -g pyright (or pip install pyright)"
fi

# Airflow skills (authoring, testing, debugging, 2->3 migration, lineage).
claude plugin marketplace add astronomer/agents >/dev/null 2>&1 || true
install_plugin astronomer-data astronomer

# pstack's standalone Claude Code distribution comes from Cursor's plugin marketplace.
claude plugin marketplace add cursor/plugins >/dev/null 2>&1 || true
install_plugin pstack cursor-plugins

log "Plugins are installed for the work profile. Run claude-work to sign in."
