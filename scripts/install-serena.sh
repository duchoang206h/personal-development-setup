#!/usr/bin/env bash
# Install Serena, the semantic code MCP server.
set -euo pipefail
# shellcheck source=scripts/lib.sh
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

check_target_platform
require uv

log "Installing or upgrading Serena"
uv tool install --upgrade -p 3.13 serena-agent

have serena || die "serena is not on PATH; add $(uv tool dir --bin) to PATH"
serena --version
path_note
log "Serena is installed. Add the MCP entry from docs/personal-opencode.md."
