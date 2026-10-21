#!/usr/bin/env bash
# Personal-machine bootstrap: install, link, and verify in one step.
set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib.sh
source "$ROOT/scripts/lib.sh"

check_target_platform

for cmd in git node npm npx opencode tmux; do
  if ! have "$cmd"; then
    die "$cmd is required. Install it, then re-run ./bootstrap.sh"
  fi
done

if ! have gh; then
  warn "GitHub CLI (gh) is missing; firstmate needs it for PR work"
elif ! gh auth status >/dev/null 2>&1; then
  warn "gh is not authenticated; run: gh auth login"
fi

log "Installing personal profile"
"$ROOT/scripts/install-personal.sh"

log "Installing skills"
"$ROOT/scripts/install-skills.sh"

log "Preparing firstmate"
"$ROOT/scripts/install-firstmate.sh"

log "Running doctor"
"$ROOT/scripts/doctor.sh"
