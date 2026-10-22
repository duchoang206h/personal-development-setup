#!/usr/bin/env bash
# Bootstrap the cloud coding box. Runs as root after entrypoint.sh unpacks the
# repository. All user-owned tools run as $DEV_USER.
set -euo pipefail

ENV_FILE="${CLOUD_AGENT_ENV_FILE:-/etc/cloud-agent/env}"
LOG_FILE="/var/log/cloud-agent/bootstrap.log"

log() { printf '[%s] %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*"; }
warn() { log "WARNING: $*"; }
die() { log "ERROR: $*"; exit 1; }

load_env() {
  [ -r "$ENV_FILE" ] || die "missing $ENV_FILE"
  # shellcheck disable=SC1090
  source "$ENV_FILE"
  : "${AWS_REGION:?AWS_REGION is required}"
  : "${DEV_USER:?DEV_USER is required}"
  : "${REPOS_PARAM:?REPOS_PARAM is required}"
  : "${GIT_IDENTITY_PARAM:?GIT_IDENTITY_PARAM is required}"
  : "${GITHUB_TOKEN_PARAM:?GITHUB_TOKEN_PARAM is required}"
  : "${OPENCODE_AUTH_PARAM:?OPENCODE_AUTH_PARAM is required}"
  : "${LOG_GROUP_NAME:?LOG_GROUP_NAME is required}"
  : "${READY_MARKER:?READY_MARKER is required}"
  : "${OPENCODE_VERSION:?OPENCODE_VERSION is required}"
}

param_value() {
  aws ssm get-parameter \
    --name "$1" \
    --with-decryption \
    --query 'Parameter.Value' \
    --output text \
    --region "$AWS_REGION" 2>/dev/null || true
}

run_as_dev() {
  sudo -H -u "$DEV_USER" -- bash -lc "$1"
}

repo_name() {
  local url="${1%/}"
  url="${url##*/}"
  printf '%s\n' "${url%.git}"
}

normalize_version() {
  grep -Eo '[0-9]+\.[0-9]+\.[0-9]+' | head -n 1 || true
}

restore_git_identity() {
  local identity name email
  identity="$(param_value "$GIT_IDENTITY_PARAM")"
  [ -n "$identity" ] && [ "$identity" != "None" ] || return 0

  name="$(printf '%s' "$identity" | jq -r '.name // empty')"
  email="$(printf '%s' "$identity" | jq -r '.email // empty')"

  if [ -n "$name" ]; then
    sudo -H -u "$DEV_USER" git config --global user.name "$name"
  fi
  if [ -n "$email" ]; then
    sudo -H -u "$DEV_USER" git config --global user.email "$email"
  fi
}

restore_github_token() {
  local token
  token="$(param_value "$GITHUB_TOKEN_PARAM")"
  if [ -z "$token" ] || [ "$token" = "None" ]; then
    warn "no GitHub token in $GITHUB_TOKEN_PARAM; private clones will fail"
    return 0
  fi

  printf '%s' "$token" | sudo -H -u "$DEV_USER" gh auth login --with-token
  sudo -H -u "$DEV_USER" gh auth setup-git
}

restore_opencode_auth() {
  local encoded target
  encoded="$(param_value "$OPENCODE_AUTH_PARAM")"
  if [ -z "$encoded" ] || [ "$encoded" = "None" ]; then
    warn "no OpenCode auth in $OPENCODE_AUTH_PARAM"
    return 0
  fi

  target="/home/${DEV_USER}/.local/share/opencode/auth.json"
  install -d -o "$DEV_USER" -g "$DEV_USER" "$(dirname "$target")"
  printf '%s' "$encoded" | base64 -d > "$target"
  chown "$DEV_USER:$DEV_USER" "$target"
  chmod 600 "$target"
  warn "restored legacy OpenCode auth.json; OpenCode v2 may require 'opencode auth login'"
}

install_opencode() {
  local bin="/home/${DEV_USER}/.opencode/bin/opencode" current
  if [ -x "$bin" ]; then
    current="$(run_as_dev "$bin --version" 2>/dev/null | normalize_version || true)"
    if [ "$current" = "$OPENCODE_VERSION" ]; then
      return 0
    fi
  fi

  run_as_dev "curl -fsSL https://opencode.ai/v2/install | bash -s -- --version '$OPENCODE_VERSION'"
}

set_npm_prefix() {
  # Keep firstmate's npm tool installs out of /usr.
  run_as_dev "npm config set prefix '/home/${DEV_USER}/.local'"
}

run_installers() {
  local repo="/home/${DEV_USER}/development-setup"
  [ -x "$repo/install.sh" ] || die "missing $repo/install.sh"

  run_as_dev "cd '$repo' && ./install.sh personal"
  run_as_dev "cd '$repo' && ./install.sh skills"
  run_as_dev "cd '$repo' && ./install.sh firstmate"
}

install_firstmate_tools() {
  local fm_bootstrap="/home/${DEV_USER}/projects/firstmate/bin/fm-bootstrap.sh"
  if [ ! -x "$fm_bootstrap" ]; then
    warn "firstmate bootstrap not found at $fm_bootstrap"
    return 0
  fi

  if run_as_dev "export PATH='/home/${DEV_USER}/.local/bin:\$PATH'; '$fm_bootstrap' install tasks-axi quota-axi gh-axi chrome-devtools-axi treehouse no-mistakes"; then
    log "firstmate toolchain installed"
  else
    warn "firstmate toolchain install failed; run fm-bootstrap inside tmux after boot"
  fi
}

install_optional_tools() {
  # Keep the personal profile's MCP servers usable. This is best-effort: the
  # box can still run OpenCode and firstmate if a tool install is unavailable.
  if run_as_dev "curl -LsSf https://astral.sh/uv/install.sh | sh"; then
    if run_as_dev "export PATH='/home/${DEV_USER}/.local/bin:\$PATH'; cd '/home/${DEV_USER}/development-setup' && ./install.sh tools"; then
      log "optional agent tools installed"
    else
      warn "optional agent tools install failed; run ./install.sh tools inside tmux"
    fi
  else
    warn "uv install failed; skipping optional agent tools"
  fi
}

clone_repos() {
  local repos_json url name dest fm_projects
  repos_json="$(param_value "$REPOS_PARAM")"
  if [ -z "$repos_json" ] || [ "$repos_json" = "None" ]; then
    if [ -r /etc/cloud-agent/repos.json ]; then
      repos_json="$(cat /etc/cloud-agent/repos.json)"
    else
      repos_json='[]'
    fi
  fi
  fm_projects="/home/${DEV_USER}/.local/share/firstmate/personal/projects"

  if ! printf '%s' "$repos_json" | jq -e 'type == "array"' >/dev/null 2>&1; then
    warn "repos parameter is not a JSON array; skipping clones"
    return 0
  fi

  while IFS= read -r url; do
    [ -n "$url" ] || continue
    case "$url" in
      git@*|ssh://*)
        warn "skipping SSH repository URL; use HTTPS: $url"
        continue
        ;;
    esac
    name="$(repo_name "$url")"
    dest="$fm_projects/$name"

    if [ -d "$dest/.git" ]; then
      log "Updating $name"
      run_as_dev "git -C '$dest' fetch --all --prune" || warn "could not update $name"
    else
      log "Cloning $name"
      run_as_dev "git clone '$url' '$dest'" || warn "could not clone $url"
    fi
  done < <(printf '%s' "$repos_json" | jq -r '.[]?')
}

write_ready_marker() {
  install -d -m 0755 "$(dirname "$READY_MARKER")"
  touch "$READY_MARKER"
}

push_log() {
  [ -n "${LOG_GROUP_NAME:-}" ] || return 0

  (
    local stream payload ts
    stream="$(hostname)-$(date -u +%Y%m%dT%H%M%SZ)"
    payload="$(mktemp)"
    trap 'rm -f "$payload"' EXIT

    aws logs create-log-stream \
      --log-group-name "$LOG_GROUP_NAME" \
      --log-stream-name "$stream" \
      --region "$AWS_REGION" 2>/dev/null || true

    ts="$(date +%s)000"
    jq -n \
      --arg msg "$(tail -c 200000 "$LOG_FILE")" \
      --argjson ts "$ts" \
      '{logEvents:[{timestamp:$ts,message:$msg}]}' > "$payload"

    if ! aws logs put-log-events \
      --log-group-name "$LOG_GROUP_NAME" \
      --log-stream-name "$stream" \
      --cli-input-json "file://$payload" \
      --region "$AWS_REGION"; then
      warn "could not push bootstrap log to CloudWatch"
    fi
  )
}

main() {
  [ "$(id -u)" -eq 0 ] || die "bootstrap must run as root"
  mkdir -p "$(dirname "$LOG_FILE")"
  exec > >(tee -a "$LOG_FILE") 2>&1
  load_env
  trap 'push_log || true' EXIT

  log "Starting bootstrap for $DEV_USER"
  restore_git_identity
  restore_github_token
  restore_opencode_auth
  install_opencode
  set_npm_prefix
  run_installers
  install_optional_tools
  install_firstmate_tools
  clone_repos
  write_ready_marker
  log "Bootstrap complete"
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  main "$@"
fi
