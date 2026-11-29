#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<'EOF'
usage: ./install.sh <command> [options]

Commands:
  personal            Link the personal OpenCode profile
  work                Link the work Claude profile into ~/.claude-work
  skills [--target]   Install pstack + stow (personal, work, or both)
  firstmate [--work]  Clone firstmate and prepare a home + launcher
  dsh [--update]      Install the personal DeepSeek Harness superagent profile
  tools               Install agent tools (nono, Serena, Context7) for OpenCode + Claude Code
  all                 personal + skills + firstmate + doctor (no work profile)
  doctor [--personal] [--work]  Check installed (or named) profiles
  help                Show this message

Examples:
  ./install.sh personal
  ./install.sh skills
  ./install.sh work
  ./install.sh skills --target work
  ./install.sh firstmate --work
  ./install.sh dsh
  ./install.sh dsh --update
  ./install.sh tools
EOF
}

case "${1:-}" in
  personal)
    shift
    exec "$ROOT/scripts/install-personal.sh" "$@"
    ;;
  work)
    shift
    exec "$ROOT/scripts/install-work.sh" "$@"
    ;;
  skills)
    shift
    exec "$ROOT/scripts/install-skills.sh" "$@"
    ;;
  firstmate)
    shift
    exec "$ROOT/scripts/install-firstmate.sh" "$@"
    ;;
  dsh)
    shift
    exec "$ROOT/scripts/install-dsh.sh" "$@"
    ;;
  tools)
    shift
    "$ROOT/scripts/install-nono.sh"
    "$ROOT/scripts/install-serena.sh"
    "$ROOT/scripts/install-claude-tools.sh"
    "$ROOT/scripts/doctor.sh"
    ;;
  all)
    shift
    "$ROOT/scripts/install-personal.sh"
    "$ROOT/scripts/install-skills.sh"
    "$ROOT/scripts/install-firstmate.sh"
    "$ROOT/scripts/doctor.sh"
    ;;
  doctor)
    shift
    exec "$ROOT/scripts/doctor.sh" "$@"
    ;;
  help|-h|--help)
    usage
    ;;
  *)
    usage >&2
    exit 1
    ;;
esac
