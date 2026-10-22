#!/usr/bin/env bash
# AWS adapter for scripts/cloud-agent. Sourced by the dispatcher.

TF_DIR="${CLOUD_AGENT_TERRAFORM_DIR:-$REPO_ROOT/infra/terraform/aws}"
TFVARS="${CLOUD_AGENT_TFVARS:-$TF_DIR/terraform.tfvars}"
TERRAFORM_BIN="${TERRAFORM_BIN:-terraform}"
DRY_RUN="${CLOUD_AGENT_DRY_RUN:-0}"

dry_run() { [ "$DRY_RUN" = "1" ]; }

run_tf() {
  if dry_run; then
    printf '+ %q -chdir=%q' "$TERRAFORM_BIN" "$TF_DIR"
    printf ' %q' "$@"
    printf '\n'
    return 0
  fi
  "$TERRAFORM_BIN" -chdir="$TF_DIR" "$@"
}

run_aws() {
  if dry_run; then
    printf '+ aws'
    printf ' %q' "$@"
    printf '\n'
    return 0
  fi
  AWS_REGION="$(aws_region)" aws "$@"
}

aws_capture() {
  AWS_REGION="$(aws_region)" aws "$@"
}

tf_output() {
  "$TERRAFORM_BIN" -chdir="$TF_DIR" output -raw "$1"
}

instance_id() {
  if [ -n "${CLOUD_AGENT_INSTANCE_ID:-}" ]; then
    printf '%s\n' "$CLOUD_AGENT_INSTANCE_ID"
    return 0
  fi
  if dry_run; then
    printf 'i-dry-run\n'
    return 0
  fi
  tf_output instance_id
}

aws_region() {
  if [ -n "${CLOUD_AGENT_AWS_REGION:-}" ]; then
    printf '%s\n' "$CLOUD_AGENT_AWS_REGION"
    return 0
  fi
  if dry_run; then
    printf 'ap-southeast-1\n'
    return 0
  fi

  local region
  if region="$(tf_output aws_region 2>/dev/null)"; then
    printf '%s\n' "$region"
    return 0
  fi
  if [ -r "$TFVARS" ]; then
    region="$(sed -n 's/^[[:space:]]*aws_region[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p' "$TFVARS" | head -n 1)"
    if [ -n "$region" ]; then
      printf '%s\n' "$region"
      return 0
    fi
  fi
  printf 'ap-southeast-1\n'
}

log_group_name() {
  if [ -n "${CLOUD_AGENT_LOG_GROUP:-}" ]; then
    printf '%s\n' "$CLOUD_AGENT_LOG_GROUP"
    return 0
  fi
  if dry_run; then
    printf '/aws/cloud-agent/bootstrap\n'
    return 0
  fi
  tf_output log_group_name
}

dev_user() {
  if [ -n "${CLOUD_AGENT_DEV_USER:-}" ]; then
    printf '%s\n' "$CLOUD_AGENT_DEV_USER"
    return 0
  fi
  if dry_run; then
    printf 'dev\n'
    return 0
  fi
  tf_output dev_user
}

require_session_manager_plugin() {
  if dry_run; then
    return 0
  fi
  have session-manager-plugin || die "session-manager-plugin is required; install the AWS Session Manager plugin"
}

warn_if_github_token_missing() {
  if dry_run; then
    return 0
  fi
  local name
  name="$(parameter_name github-token)"
  if ! aws_capture ssm get-parameter --name "$name" >/dev/null 2>&1; then
    warn "$name is missing; run cloud-agent secrets push before the first boot"
  fi
}

ssm_prefix() {
  if [ -n "${CLOUD_AGENT_SSM_PREFIX:-}" ]; then
    printf '%s\n' "$CLOUD_AGENT_SSM_PREFIX"
    return 0
  fi
  if dry_run; then
    printf '/cloud-agent\n'
    return 0
  fi

  local prefix project
  if prefix="$(tf_output ssm_parameter_prefix 2>/dev/null)"; then
    printf '%s\n' "$prefix"
    return 0
  fi
  project=""
  if [ -r "$TFVARS" ]; then
    project="$(sed -n 's/^[[:space:]]*project_name[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p' "$TFVARS" | head -n 1)"
  fi
  printf '/%s\n' "${project:-cloud-agent}"
}

parameter_name() {
  printf '%s/%s\n' "$(ssm_prefix)" "$1"
}

wait_for_ssm() {
  local id="$1" ping i=0
  while [ "$i" -lt 60 ]; do
    ping="$(aws_capture ssm describe-instance-information \
      --filters "Key=InstanceIds,Values=$id" \
      --query 'InstanceInformationList[0].PingStatus' \
      --output text 2>/dev/null || true)"
    if [ "$ping" = "Online" ]; then
      log "SSM is online for $id"
      return 0
    fi
    sleep 5
    i=$((i + 1))
  done
  die "instance $id did not become SSM Online"
}

wait_for_ready() {
  local id="$1" cmd_id status
  log "Waiting for the bootstrap readiness marker (up to 10 minutes)"
  # shellcheck disable=SC2016 # the SSM agent expands the command, not this shell
  cmd_id="$(aws_capture ssm send-command \
    --document-name AWS-RunShellScript \
    --instance-ids "$id" \
    --timeout-seconds 900 \
    --parameters '{"commands":["for i in $(seq 1 60); do test -f /var/lib/cloud-agent/ready && exit 0; sleep 10; done; exit 1"]}' \
    --query 'Command.CommandId' \
    --output text)"

  aws_capture ssm wait command-executed --command-id "$cmd_id" --instance-id "$id" >/dev/null 2>&1 || true
  status="$(aws_capture ssm get-command-invocation \
    --command-id "$cmd_id" \
    --instance-id "$id" \
    --query 'Status' \
    --output text 2>/dev/null || true)"

  if [ "$status" = "Success" ]; then
    log "Bootstrap readiness marker found"
  else
    warn "bootstrap readiness marker not found; attaching to the box anyway"
  fi
}

ssm_attach() {
  local id="$1" user
  user="$(dev_user)"
  run_aws ssm start-session \
    --target "$id" \
    --document-name AWS-StartInteractiveCommand \
    --parameters "{\"command\":[\"sudo -H -u $user tmux new -A -s main\"]}"
}

put_secret() {
  local name="$1" value="$2"
  (
    local tmp
    tmp="$(mktemp)"
    trap 'rm -f "$tmp"' EXIT
    chmod 600 "$tmp"
    printf '%s' "$value" | python3 -c \
      'import json,sys; print(json.dumps({"Name": sys.argv[1], "Type": "SecureString", "Value": sys.stdin.read(), "Overwrite": True}))' \
      "$name" > "$tmp"
    run_aws ssm put-parameter --cli-input-json "file://$tmp"
  )
}

cmd_up() {
  local id
  require_session_manager_plugin
  warn_if_github_token_missing
  id="$(instance_id)"
  log "Starting instance $id"
  run_aws ec2 start-instances --instance-ids "$id"
  if dry_run; then
    ssm_attach "$id"
    return 0
  fi
  wait_for_ssm "$id"
  wait_for_ready "$id"
  ssm_attach "$id"
}

cmd_down() {
  run_aws ec2 stop-instances --instance-ids "$(instance_id)"
}

cmd_status() {
  local id state ping
  id="$(instance_id)"

  if dry_run; then
    printf 'instance: %s\nregion: %s\nstate: (dry-run)\nssm: (dry-run)\nlog group: %s\n' \
      "$id" "$(aws_region)" "$(log_group_name)"
    return 0
  fi

  state="$(aws_capture ec2 describe-instances \
    --instance-ids "$id" \
    --query 'Reservations[0].Instances[0].State.Name' \
    --output text)"
  ping="$(aws_capture ssm describe-instance-information \
    --filters "Key=InstanceIds,Values=$id" \
    --query 'InstanceInformationList[0].PingStatus' \
    --output text 2>/dev/null || true)"

  printf 'instance: %s\nregion: %s\nstate: %s\nssm: %s\nlog group: %s\n' \
    "$id" "$(aws_region)" "$state" "${ping:-Unknown}" "$(log_group_name)"
}

cmd_shell() {
  local id user
  require_session_manager_plugin
  id="$(instance_id)"
  user="$(dev_user)"
  run_aws ssm start-session \
    --target "$id" \
    --document-name AWS-StartInteractiveCommand \
    --parameters "{\"command\":[\"sudo -H -u $user bash -l\"]}"
}

cmd_attach() {
  require_session_manager_plugin
  ssm_attach "$(instance_id)"
}

cmd_logs() {
  run_aws logs tail "$(log_group_name)" --follow --since 1h
}

cmd_bootstrap() {
  local id cmd_id status stderr
  id="$(instance_id)"

  if dry_run; then
    run_aws ssm send-command \
      --document-name AWS-RunShellScript \
      --instance-ids "$id" \
      --parameters '{"commands":["systemctl restart cloud-agent-bootstrap.service"]}'
    return 0
  fi

  cmd_id="$(aws_capture ssm send-command \
    --document-name AWS-RunShellScript \
    --instance-ids "$id" \
    --comment "cloud-agent bootstrap" \
    --parameters '{"commands":["systemctl restart cloud-agent-bootstrap.service"]}' \
    --query 'Command.CommandId' \
    --output text)"

  if ! aws_capture ssm wait command-executed --command-id "$cmd_id" --instance-id "$id"; then
    warn "bootstrap command did not finish cleanly"
  fi

  status="$(aws_capture ssm get-command-invocation \
    --command-id "$cmd_id" \
    --instance-id "$id" \
    --query 'Status' \
    --output text 2>/dev/null || true)"

  if [ "$status" != "Success" ]; then
    stderr="$(aws_capture ssm get-command-invocation \
      --command-id "$cmd_id" \
      --instance-id "$id" \
      --query 'StandardErrorContent' \
      --output text 2>/dev/null || true)"
    if [ -n "$stderr" ]; then
      printf '%s\n' "$stderr" >&2
    fi
    die "bootstrap failed with status ${status:-Unknown}"
  fi

  aws_capture ssm get-command-invocation \
    --command-id "$cmd_id" \
    --instance-id "$id" \
    --query 'StandardOutputContent' \
    --output text || true
}

cmd_secrets() {
  case "${1:-}" in
    push)
      shift
      cmd_secrets_push "$@"
      ;;
    *)
      die "usage: cloud-agent secrets push"
      ;;
  esac
}

cmd_secrets_push() {
  local github_param opencode_param auth
  github_param="$(parameter_name github-token)"
  opencode_param="$(parameter_name opencode-auth)"

  if dry_run; then
    printf 'would push %s\n' "$github_param"
    printf 'would push %s\n' "$opencode_param"
    return 0
  fi

  require gh
  local token
  token="$(gh auth token)" || die "gh auth token failed; run gh auth login"
  put_secret "$github_param" "$token"

  auth="${XDG_DATA_HOME:-$HOME/.local/share}/opencode/auth.json"
  if [ -f "$auth" ]; then
    put_secret "$opencode_param" "$(base64 -w0 < "$auth")"
  else
    warn "missing $auth; skipped legacy OpenCode auth"
    if [ -f "${XDG_DATA_HOME:-$HOME/.local/share}/opencode/opencode.db" ]; then
      warn "OpenCode v2 stores provider auth in opencode.db; run 'opencode auth login' on the box"
    fi
  fi
}

cmd_repos() {
  case "${1:-}" in
    sync)
      shift
      cmd_repos_sync "$@"
      ;;
    *)
      die "usage: cloud-agent repos sync [url...]"
      ;;
  esac
}

cmd_repos_sync() {
  local json url id state
  for url in "$@"; do
    case "$url" in
      git@*|ssh://*)
        die "SSH repository URLs are not supported; use HTTPS: $url"
        ;;
    esac
  done

  if [ "$#" -gt 0 ]; then
    json="$(python3 -c 'import json,sys; print(json.dumps(sys.argv[1:]))' "$@")"
    run_aws ssm put-parameter \
      --name "$(parameter_name repos)" \
      --type String \
      --value "$json" \
      --overwrite
  else
    if dry_run; then
      printf 'would keep the current %s value\n' "$(parameter_name repos)"
    fi
  fi

  if ! dry_run; then
    id="$(instance_id)"
    state="$(aws_capture ec2 describe-instances \
      --instance-ids "$id" \
      --query 'Reservations[0].Instances[0].State.Name' \
      --output text 2>/dev/null || true)"
    if [ "$state" != "running" ]; then
      warn "instance $id is ${state:-unknown}; start it with cloud-agent up, then run cloud-agent bootstrap"
      return 0
    fi
  fi

  cmd_bootstrap
}

cmd_init() {
  "$REPO_ROOT/scripts/init-state.sh"
  run_tf init -backend-config=backend.hcl
}

cmd_plan() {
  local args=(plan -input=false)
  if [ -f "$TFVARS" ]; then
    args+=(-var-file="$TFVARS")
  fi
  run_tf "${args[@]}"
}

cmd_apply() {
  local args=(apply -input=false)
  if [ -f "$TFVARS" ]; then
    args+=(-var-file="$TFVARS")
  fi
  run_tf "${args[@]}"
}

cmd_destroy() {
  local args=(destroy)
  if [ -f "$TFVARS" ]; then
    args+=(-var-file="$TFVARS")
  fi
  run_tf "${args[@]}"
}
