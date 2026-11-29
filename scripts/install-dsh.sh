#!/usr/bin/env bash
# Install the personal DeepSeek Harness superagent profile.
set -euo pipefail
# shellcheck source=scripts/lib.sh
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

PROFILE_TEMPLATE="$REPO_ROOT/profiles/dsh-superagent"
export DSH_HOME="${DSH_HOME:-$HOME/.dsh}"
PROFILE="${DSH_SUPERAGENT_PROFILE:-superagent}"
CHECKOUT="${DSH_SUPERAGENT_ROOT:-$HOME/projects/dsh-superagent-prototype}"
REPO_URL="${DSH_SUPERAGENT_REPO:-https://github.com/deepseek-ai/dsh-superagent-prototype.git}"
PROFILE_ROOT="$DSH_HOME/profiles/$PROFILE"
STATE_DIR="$DSH_HOME/state/$PROFILE"
BIN="$HOME/.local/bin"
UPDATE=0

case "${1:-}" in
  --update) UPDATE=1 ;;
  "") ;;
  *)
    die "unknown option: $1 (usage: install-dsh.sh [--update])"
    ;;
esac

check_target_platform
require git
have node || die "node is required; install Node.js 22.19+ or 24+"
have pnpm || die "pnpm is required to build the bundle; install pnpm 11 (corepack enable)"
have dsh || die "dsh is required; install it with: npm install -g @deepseek-ai/dsh@0.2.1-rc.3"
have tmux || warn "tmux is missing; the dsh-superagent launcher needs it"
have python3 || warn "python3 is missing; the bundle's control script needs it"
have gh || warn "GitHub CLI is missing; first-time setup needs it for the agent account"
[ -f "$PROFILE_TEMPLATE/cordis.patch.yml" ] || die "missing $PROFILE_TEMPLATE/cordis.patch.yml"

mkdir -p "$BIN" "$DSH_HOME/profiles"

# 1. Bundle checkout.
if [ -d "$CHECKOUT/.git" ]; then
  log "Using existing checkout: $CHECKOUT"
  if [ "$UPDATE" = "1" ]; then
    log "Updating checkout"
    git -C "$CHECKOUT" pull --ff-only || warn "Could not fast-forward $CHECKOUT; continuing with the current revision"
  fi
else
  if [ -e "$CHECKOUT" ]; then
    die "$CHECKOUT exists but is not a git checkout; move it aside and re-run"
  fi
  log "Cloning $REPO_URL"
  git clone --depth 1 "$REPO_URL" "$CHECKOUT"
fi

# 2. Build the bundle.
log "Installing bundle dependencies"
if ! ( cd "$CHECKOUT" && pnpm install --frozen-lockfile ); then
  die "pnpm install --frozen-lockfile failed. The lockfile may not match package.json; fix or update $CHECKOUT, then re-run. Not retrying, because an unlocked install could pull unreviewed versions."
fi
log "Building bundle"
( cd "$CHECKOUT" && pnpm build )
[ -f "$CHECKOUT/lib/index.js" ] || die "build did not produce $CHECKOUT/lib/index.js"

# 3. DSH profile. --dump-config creates the profile without booting it.
if [ ! -d "$PROFILE_ROOT" ]; then
  log "Creating DSH profile '$PROFILE' from the web template"
  dsh "$PROFILE" --from-default-profile web --dump-config >/dev/null
elif [ ! -f "$PROFILE_ROOT/package.json" ]; then
  die "$PROFILE_ROOT exists but has no package.json; remove it and re-run"
fi

# 4. Bundle dependency. Skip the write when the link already matches so a
# running service is not restarted for nothing.
if grep -qF "\"dsh-superagent\": \"link:$CHECKOUT\"" "$PROFILE_ROOT/package.json" 2>/dev/null; then
  log "Bundle already linked in profile '$PROFILE'"
else
  log "Installing the bundle into profile '$PROFILE'"
  dsh plugin --profile "$PROFILE" add "link:$CHECKOUT"
fi

# 5. Machine configuration. stateDir must be absolute, so this file belongs to
# the machine and is rendered, not linked. A profile created from the web
# template starts with an empty patch ([]), so replace that one too.
PATCH="$PROFILE_ROOT/cordis.patch.yml"
if [ -f "$PATCH" ] && grep -Eq '^[[:space:]]*-[[:space:]]*id:[[:space:]]*dsh-superagent([[:space:]]|$)' "$PATCH"; then
  warn "Keeping existing machine config: $PATCH"
  warn "Merge changes from $PROFILE_TEMPLATE/cordis.patch.yml by hand"
else
  [ -e "$PATCH" ] && backup_path "$PATCH"
  mkdir -p "$STATE_DIR"
  escaped_state="$(printf '%s' "$STATE_DIR" | sed 's/[&|\\]/\\&/g')"
  ( umask 077; sed "s|@DSH_STATE_DIR@|$escaped_state|g" "$PROFILE_TEMPLATE/cordis.patch.yml" > "$PATCH" )
  log "Wrote $PATCH"
fi

# 6. Launcher.
install_launcher "$REPO_ROOT/scripts/shell/dsh-superagent" "$BIN/dsh-superagent"

path_note
log "DSH superagent profile '$PROFILE' installed."
log "Start it with: dsh-superagent start"
log "First-time setup: read $CHECKOUT/SETUP.md and let an agent follow it with you."
