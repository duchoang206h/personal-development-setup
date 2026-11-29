#!/usr/bin/env bash
# Install the personal OpenCode profile.
set -euo pipefail
# shellcheck source=scripts/lib.sh
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

PROFILE="$REPO_ROOT/profiles/opencode-personal"
CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/opencode"
BIN="$HOME/.local/bin"

check_target_platform
require git
have opencode || warn "opencode is not on PATH; install it before launching"
[ -f "$PROFILE/opencode.jsonc" ] || die "missing $PROFILE/opencode.jsonc"

mkdir -p "$CONFIG" "$BIN"

# OpenCode reads .jsonc. A leftover .json would compete with it, so move it aside.
if [ -e "$CONFIG/opencode.json" ]; then
  warn "Found $CONFIG/opencode.json; moving it aside so opencode.jsonc is authoritative"
  backup_path "$CONFIG/opencode.json"
fi

link_file "$PROFILE/opencode.jsonc" "$CONFIG/opencode.jsonc"
link_file "$PROFILE/AGENTS.md" "$CONFIG/AGENTS.md"
link_files_into "$PROFILE/agents" "$CONFIG/agents"
link_files_into "$PROFILE/commands" "$CONFIG/commands"
link_dir "$REPO_ROOT/shared/skills" "$CONFIG/dev-setup-skills"

install_launcher "$REPO_ROOT/scripts/shell/opencode-personal" "$BIN/opencode-personal"

path_note
log "Personal OpenCode profile installed."
log "Next: ./install.sh skills && ./install.sh firstmate"
