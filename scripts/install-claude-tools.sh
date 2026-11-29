#!/usr/bin/env bash
# Register agent tools with Claude Code: Serena and Context7 in the default profile
# (~/.claude). The work profile is opt-in (CLAUDE_TOOL_TARGETS="work" or
# "default work") and gets Serena only. Context7 is a remote service, so it is never
# added to the work profile, and every run removes an existing user-scope entry.
set -euo pipefail
# shellcheck source=scripts/lib.sh
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

WORK_DIR="$WORK_CLAUDE_DIR"

check_target_platform
if ! have claude; then
  warn "claude is not on PATH; skipping Claude Code tool setup"
  exit 0
fi

if [ -n "${CLAUDE_TOOL_TARGETS:-}" ]; then
  read -r -a TARGETS <<<"$CLAUDE_TOOL_TARGETS"
else
  TARGETS=(default)
fi

# Run claude against one profile without leaking a caller's CLAUDE_CONFIG_DIR.
claude_for() {
  local target="$1"; shift
  case "$target" in
    default) env -u CLAUDE_CONFIG_DIR claude "$@" ;;
    work)    CLAUDE_CONFIG_DIR="$WORK_DIR" claude "$@" ;;
    *) die "unknown Claude target: $target (use default or work)" ;;
  esac
}

add_mcp() {
  local target="$1" name="$2"; shift 2
  if claude_for "$target" mcp get "$name" >/dev/null 2>&1; then
    log "[$target] MCP server already configured: $name"
    return 0
  fi
  log "[$target] Adding MCP server: $name"
  if ! claude_for "$target" mcp add --scope user "$name" "$@"; then
    warn "[$target] Could not add MCP server $name"
  fi
}

for target in "${TARGETS[@]}"; do
  if have serena; then
    add_mcp "$target" serena -- serena start-mcp-server --context=claude-code --project-from-cwd
  else
    warn "[$target] serena is not installed; skipping Serena MCP (run: ./scripts/install-serena.sh)"
  fi
  if [ "$target" != work ]; then
    add_mcp "$target" context7 --transport http https://mcp.context7.com/mcp
  fi
done

if [ -d "$WORK_DIR" ] && claude_for work mcp get context7 >/dev/null 2>&1; then
  log "[work] Removing MCP server: context7"
  claude_for work mcp remove --scope user context7 ||
    warn "[work] Could not remove context7 at user scope; check: CLAUDE_CONFIG_DIR=$WORK_DIR claude mcp get context7"
fi

log "Claude Code tools configured for: ${TARGETS[*]}"
log "Try: nono run --profile nolabs-ai/claude -- claude"
