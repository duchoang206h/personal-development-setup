#!/usr/bin/env bash
# Install the curated skill packs.
set -euo pipefail
# shellcheck source=scripts/lib.sh
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

TARGET="personal"
if [ "${1:-}" = "--target" ]; then
  TARGET="${2:-}"
  shift 2 || true
elif [ "${1:-}" = "--work" ]; then
  TARGET="work"
  shift || true
fi

case "$TARGET" in
  personal|work|both) ;;
  *) die "usage: install-skills.sh [--target personal|work|both] [--work]" ;;
esac

install_opencode_skills() {
  require npx
  log "Installing pstack for OpenCode (all skills)"
  npx -y skills@latest add backnotprop/pstack \
    --global --agent opencode --skill '*' --yes

  log "Installing firstmate's standalone stow skill for OpenCode"
  npx -y skills@latest add kunchenguid/firstmate \
    --global --agent opencode --skill stow --yes

  log "Installing the Simple English writing skill for OpenCode"
  npx -y skills@latest add AminBlg/SimpleEnglish \
    --global --agent opencode --skill simple-english --yes
}

install_work_skills() {
  local claude_dir="${CLAUDE_CONFIG_DIR:-$HOME/.claude-work}"
  mkdir -p "$claude_dir/skills"
  link_dir "$REPO_ROOT/shared/skills/stow" "$claude_dir/skills/stow"
  log "Linked stow into $claude_dir/skills"
  log "pstack and superpowers are installed as Claude plugins by ./install.sh work"
}

case "$TARGET" in
  personal) install_opencode_skills ;;
  work) install_work_skills ;;
  both) install_opencode_skills; install_work_skills ;;
esac
