#!/usr/bin/env bash
# Read-only health check for the development setup.
set -euo pipefail
# shellcheck source=scripts/lib.sh
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

FAIL=0
WARN=0

ok()   { printf '  \033[1;32mok\033[0m   %s\n' "$*"; }
warn() { printf '  \033[1;33mwarn\033[0m %s\n' "$*"; WARN=$((WARN + 1)); }
bad()  { printf '  \033[1;31mfail\033[0m %s\n' "$*"; FAIL=$((FAIL + 1)); }
info() { printf '  \033[1;34minfo\033[0m %s\n' "$*"; }

check_cmd() {
  local cmd="$1" required="${2:-no}"
  if have "$cmd"; then
    ok "$cmd: $(command -v "$cmd")"
  elif [ "$required" = "yes" ]; then
    bad "$cmd is missing"
  else
    warn "$cmd is missing (optional for this step)"
  fi
}

check_link() {
  local src="$1" dest="$2" label="$3"
  if [ ! -L "$dest" ]; then
    bad "$label: $dest is not a symlink"
  elif [ "$(readlink -f -- "$dest")" != "$(readlink -f -- "$src")" ]; then
    bad "$label: $dest points to $(readlink -- "$dest")"
  elif [ ! -e "$dest" ]; then
    bad "$label: broken symlink $dest"
  else
    ok "$label: $dest"
  fi
}

printf '\nDevelopment setup doctor\n'
printf '=========================\n'

printf '\nCore tools\n'
check_cmd git yes
check_cmd node yes
check_cmd npm yes
check_cmd npx yes
check_cmd opencode yes
check_cmd tmux yes
check_cmd gh no
check_cmd nono no
check_cmd serena no

if have gh; then
  if gh auth status >/dev/null 2>&1; then
    ok "gh: authenticated"
  else
    warn "gh: not authenticated (run: gh auth login)"
  fi
fi

printf '\nPersonal OpenCode\n'
CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/opencode"
PROFILE="$REPO_ROOT/profiles/opencode-personal"
if [ -f "$CONFIG/opencode.jsonc" ]; then
  check_link "$PROFILE/opencode.jsonc" "$CONFIG/opencode.jsonc" "config"
else
  bad "OpenCode config missing; run ./install.sh personal"
fi
check_link "$PROFILE/AGENTS.md" "$CONFIG/AGENTS.md" "global instructions"
check_link "$PROFILE/agents" "$CONFIG/agents" "agents"
check_link "$PROFILE/commands" "$CONFIG/commands" "commands"
check_link "$REPO_ROOT/shared/skills" "$CONFIG/dev-setup-skills" "local skills"
if [ -f "$CONFIG/dev-setup-skills/stow/SKILL.md" ]; then
  ok "stow skill is reachable"
else
  bad "stow skill is missing"
fi

printf '\nDSH superagent\n'
DSH_HOME_DIR="${DSH_HOME:-$HOME/.dsh}"
DSH_PROFILE_NAME="${DSH_SUPERAGENT_PROFILE:-superagent}"
DSH_PROFILE_DIR="$DSH_HOME_DIR/profiles/$DSH_PROFILE_NAME"
DSH_CHECKOUT="${DSH_SUPERAGENT_ROOT:-$HOME/projects/dsh-superagent-prototype}"
if have dsh; then
  ok "dsh: $(dsh --version 2>/dev/null || echo installed)"
else
  warn "dsh is missing (install: npm install -g @deepseek-ai/dsh@0.2.1-rc.3)"
fi
if have pnpm; then
  ok "pnpm: $(pnpm --version 2>/dev/null || echo installed)"
else
  warn "pnpm is missing (needed to build the bundle)"
fi
if [ -d "$DSH_CHECKOUT/.git" ]; then
  ok "bundle checkout: $DSH_CHECKOUT"
  if [ -f "$DSH_CHECKOUT/lib/index.js" ]; then
    ok "bundle is built"
  else
    warn "bundle is not built (run: ./install.sh dsh)"
  fi
else
  warn "bundle checkout missing (run: ./install.sh dsh)"
fi
if [ -d "$DSH_PROFILE_DIR" ]; then
  ok "profile: $DSH_PROFILE_DIR"
  if grep -qF '"dsh-superagent"' "$DSH_PROFILE_DIR/package.json" 2>/dev/null; then
    ok "bundle is linked into the profile"
  else
    warn "bundle is not installed (run: ./install.sh dsh)"
  fi
  if [ -f "$DSH_PROFILE_DIR/cordis.patch.yml" ]; then
    if grep -Eq '^[[:space:]]+stateDir:[[:space:]]+/' "$DSH_PROFILE_DIR/cordis.patch.yml"; then
      ok "machine config has an absolute stateDir"
    else
      warn "stateDir in $DSH_PROFILE_DIR/cordis.patch.yml is missing or not absolute"
    fi
  else
    warn "machine config missing (run: ./install.sh dsh)"
  fi
else
  warn "profile missing (run: ./install.sh dsh)"
fi
if [ -x "$HOME/.local/bin/dsh-superagent" ]; then
  ok "dsh-superagent launcher"
else
  warn "dsh-superagent launcher missing (run: ./install.sh dsh)"
fi

printf '\nInstalled skill packs\n'
if [ -f "$HOME/.agents/skills/poteto-mode/SKILL.md" ]; then
  ok "pstack poteto-mode"
else
  warn "pstack is not installed (run: ./install.sh skills)"
fi
if [ -f "$HOME/.agents/skills/stow/SKILL.md" ]; then
  ok "stow (OpenCode global)"
else
  warn "stow is not installed globally (run: ./install.sh skills)"
fi
if [ -f "$HOME/.agents/skills/simple-english/SKILL.md" ]; then
  ok "simple-english (OpenCode global)"
else
  warn "simple-english is not installed globally (run: ./install.sh skills)"
fi
if grep -q 'superpowers@git+' "$PROFILE/opencode.jsonc" 2>/dev/null; then
  ok "superpowers is configured as an OpenCode plugin"
else
  warn "superpowers plugin is not configured"
fi

printf '\nLaunchers\n'
for launcher in opencode-personal fm-personal; do
  if [ -x "$HOME/.local/bin/$launcher" ]; then
    ok "$HOME/.local/bin/$launcher"
  else
    warn "$launcher is not installed (run: ./install.sh personal / firstmate)"
  fi
done

printf '\nFirstmate\n'
FM_ROOT="${FIRSTMATE_ROOT:-$HOME/projects/firstmate}"
FM_HOME="${FIRSTMATE_PERSONAL_HOME:-$HOME/.local/share/firstmate/personal}"
if [ -d "$FM_ROOT/.git" ]; then
  ok "checkout: $FM_ROOT ($(git -C "$FM_ROOT" rev-parse --short HEAD 2>/dev/null || echo unknown))"
else
  warn "firstmate checkout missing (run: ./install.sh firstmate)"
fi
if [ -d "$FM_HOME" ]; then
  ok "personal home: $FM_HOME"
  [ -f "$FM_HOME/config/backend" ] && info "backend: $(cat "$FM_HOME/config/backend")"
  [ -f "$FM_HOME/config/crew-harness" ] && info "crew harness: $(cat "$FM_HOME/config/crew-harness")"
else
  warn "personal firstmate home missing (run: ./install.sh firstmate)"
fi

printf '\nFirstmate toolchain\n'
for cmd in tasks-axi quota-axi gh-axi chrome-devtools-axi treehouse no-mistakes; do
  if have "$cmd"; then
    ok "$cmd"
  else
    warn "$cmd is missing (firstmate bootstrap will offer the install command)"
  fi
done
if have jq; then
  ok "jq"
else
  warn "jq is missing (needed for dispatch profiles and non-tmux backends)"
fi

printf '\nAgent tools\n'
if have nono; then
  ok "nono: $(nono --version 2>/dev/null || echo installed)"
  if nono list --installed 2>/dev/null | grep -q '^nolabs-ai/opencode'; then
    ok "nono OpenCode pack"
  else
    warn "nono OpenCode pack is missing (run: nono pull nolabs-ai/opencode)"
  fi
  if nono list --installed 2>/dev/null | grep -q '^nolabs-ai/claude[[:space:]]'; then
    ok "nono Claude Code pack"
  else
    warn "nono Claude Code pack is missing (run: nono pull nolabs-ai/claude)"
  fi
else
  warn "nono is missing (run: ./scripts/install-nono.sh)"
fi
if have serena; then
  ok "serena: $(serena --version 2>/dev/null || echo installed)"
  if grep -q '"serena"' "$CONFIG/opencode.jsonc" 2>/dev/null; then
    ok "Serena MCP is configured"
  else
    warn "Serena MCP is not configured in $CONFIG/opencode.jsonc"
  fi
else
  warn "serena is missing (run: ./scripts/install-serena.sh)"
fi
if grep -q '"context7"' "$CONFIG/opencode.jsonc" 2>/dev/null; then
  ok "Context7 MCP is configured"
else
  warn "Context7 MCP is not configured in $CONFIG/opencode.jsonc"
fi
if have claude; then
  for server in serena context7; do
    if env -u CLAUDE_CONFIG_DIR claude mcp get "$server" >/dev/null 2>&1; then
      ok "Claude Code MCP: $server"
    else
      warn "Claude Code MCP $server is missing (run: ./scripts/install-claude-tools.sh)"
    fi
  done
fi

printf '\nWork Claude Code\n'
CLAUDE_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude-work}"
if [ -d "$CLAUDE_DIR" ]; then
  check_link "$REPO_ROOT/profiles/claude-work/CLAUDE.md" "$CLAUDE_DIR/CLAUDE.md" "instructions"
  check_link "$REPO_ROOT/profiles/claude-work/settings.json" "$CLAUDE_DIR/settings.json" "settings"
  check_link "$REPO_ROOT/profiles/claude-work/agents" "$CLAUDE_DIR/agents" "agents"
  check_link "$REPO_ROOT/profiles/claude-work/commands" "$CLAUDE_DIR/commands" "commands"
  check_link "$REPO_ROOT/shared/skills/redshift-guide" "$CLAUDE_DIR/skills/redshift-guide" "redshift-guide skill"
  if have claude; then
    if CLAUDE_CONFIG_DIR="$CLAUDE_DIR" claude plugin list >/dev/null 2>&1; then
      ok "Claude plugins are readable"
    else
      warn "Could not list work Claude plugins; run claude-work to sign in"
    fi
    for server in serena context7; do
      if CLAUDE_CONFIG_DIR="$CLAUDE_DIR" claude mcp get "$server" >/dev/null 2>&1; then
        ok "work MCP: $server"
      else
        warn "work MCP $server is missing (run: ./install.sh tools)"
      fi
    done
  else
    warn "claude is not installed; work profile is staged but unusable"
  fi
  if [ -x "$HOME/.local/bin/claude-work" ]; then
    ok "claude-work launcher"
  else
    bad "claude-work launcher missing"
  fi
else
  info "work profile not installed on this machine (expected on personal machines)"
fi

printf '\nSummary: %d failure(s), %d warning(s)\n' "$FAIL" "$WARN"
if [ "$FAIL" -gt 0 ]; then
  exit 1
fi
