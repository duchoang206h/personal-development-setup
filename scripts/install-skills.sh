#!/usr/bin/env bash
# Install the curated skill packs.
set -euo pipefail
# shellcheck source=scripts/lib.sh
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib.sh"
# shellcheck source=scripts/versions.sh
source "$REPO_ROOT/scripts/versions.sh"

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
  npx -y "skills@$SKILLS_CLI_VERSION" add "https://github.com/cursor/plugins/tree/$PSTACK_REF/pstack" \
    --global --agent opencode --skill '*' --yes

  local skill
  for skill in property-based-testing differential-review; do
    log "Installing $skill (Trail of Bits) for OpenCode"
    npx -y "skills@$SKILLS_CLI_VERSION" add "trailofbits/skills@$TRAILOFBITS_REF" \
      --global --agent opencode --skill "$skill" --yes
  done

  log "Installing firstmate's standalone stow skill for OpenCode"
  npx -y "skills@$SKILLS_CLI_VERSION" add kunchenguid/firstmate \
    --global --agent opencode --skill stow --yes

  log "Installing the Simple English writing skill for OpenCode"
  npx -y "skills@$SKILLS_CLI_VERSION" add AminBlg/SimpleEnglish \
    --global --agent opencode --skill simple-english --yes
}

install_work_skills() {
  local claude_dir="$WORK_CLAUDE_DIR"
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
