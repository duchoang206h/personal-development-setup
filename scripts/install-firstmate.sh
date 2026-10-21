#!/usr/bin/env bash
# Clone firstmate and prepare an isolated operational home.
set -euo pipefail
# shellcheck source=scripts/lib.sh
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

MODE="personal"
while [ $# -gt 0 ]; do
  case "$1" in
    --work) MODE="work"; shift ;;
    --personal) MODE="personal"; shift ;;
    -h|--help)
      cat <<'EOF'
usage: install-firstmate.sh [--personal|--work]

  --personal   OpenCode primary, FM_HOME=~/.local/share/firstmate/personal (default)
  --work       Claude Code primary, FM_HOME=~/.local/share/firstmate/work

Environment overrides:
  FIRSTMATE_ROOT            firstmate checkout (default ~/projects/firstmate)
  FIRSTMATE_PERSONAL_HOME   personal operational home
  FIRSTMATE_WORK_HOME       work operational home
EOF
      exit 0
      ;;
    *) die "unknown argument: $1" ;;
  esac
done

check_target_platform
require git

FM_ROOT="${FIRSTMATE_ROOT:-$HOME/projects/firstmate}"
if [ "$MODE" = "work" ]; then
  FM_HOME="${FIRSTMATE_WORK_HOME:-$HOME/.local/share/firstmate/work}"
  HARNESS="claude"
  LAUNCHER="fm-work"
else
  FM_HOME="${FIRSTMATE_PERSONAL_HOME:-$HOME/.local/share/firstmate/personal}"
  HARNESS="opencode"
  LAUNCHER="fm-personal"
fi
BIN="$HOME/.local/bin"

if [ ! -d "$FM_ROOT/.git" ]; then
  log "Cloning firstmate into $FM_ROOT"
  mkdir -p "$(dirname -- "$FM_ROOT")"
  git clone https://github.com/kunchenguid/firstmate.git "$FM_ROOT"
else
  log "Using existing firstmate checkout: $FM_ROOT"
  git -C "$FM_ROOT" rev-parse --short HEAD 2>/dev/null | sed 's/^/    HEAD /'
fi

log "Preparing $MODE firstmate home: $FM_HOME"
mkdir -p "$FM_HOME/projects" "$FM_HOME/data" "$FM_HOME/state" "$FM_HOME/config"

# Do not overwrite an explicit choice the captain made later.
if [ ! -f "$FM_HOME/config/backend" ]; then
  printf 'tmux\n' > "$FM_HOME/config/backend"
  log "Set runtime backend: tmux"
fi

if [ ! -f "$FM_HOME/config/crew-harness" ]; then
  printf '%s\n' "$HARNESS" > "$FM_HOME/config/crew-harness"
  log "Set crew harness: $HARNESS"
fi

if [ ! -f "$FM_HOME/data/captain.md" ]; then
  if [ "$MODE" = "work" ]; then
    cat > "$FM_HOME/data/captain.md" <<'EOF'
# Captain preferences

- This home is for work projects only. Never clone or modify personal projects here.
- Follow the employing organization's engineering, security, and data-handling rules.
- Lead with the outcome and the evidence; keep reports short.
- Prefer isolated worktrees and small, reviewable changes.
- Ask before irreversible actions. Otherwise proceed and report the result.
- Use the work Claude Code profile (`claude-work`) and its managed policy.
EOF
  else
    cat > "$FM_HOME/data/captain.md" <<'EOF'
# Captain preferences

- This home is for personal projects only. Work projects belong to the work firstmate home.
- Lead with the outcome and the evidence; keep reports short.
- Prefer isolated worktrees and small, reviewable changes.
- Use pstack for non-trivial engineering work and verify with real commands.
- Ask before irreversible actions. Otherwise proceed and report the result.
- Keep credentials, tokens, and private data out of task briefs and reports.
EOF
  fi
  log "Seeded data/captain.md"
fi

install_launcher "$REPO_ROOT/scripts/shell/$LAUNCHER" "$BIN/$LAUNCHER"
path_note

log "Firstmate $MODE home is ready."
log "Launch with: $LAUNCHER"
log "First launch will run firstmate bootstrap and report missing tools; approve installs there."
log "It also needs: gh auth login"
