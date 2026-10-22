#!/usr/bin/env bash
# Dry-run tests for the cloud-agent CLI. No AWS or Terraform calls are made.
set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
CLI="$ROOT/scripts/cloud-agent"
INIT="$ROOT/scripts/init-state.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fail() {
  printf 'FAIL: %s\n' "$*" >&2
  exit 1
}

run_cli() {
  env \
    CLOUD_AGENT_DRY_RUN=1 \
    CLOUD_AGENT_INSTANCE_ID=i-test \
    CLOUD_AGENT_AWS_REGION=ap-southeast-1 \
    CLOUD_AGENT_LOG_GROUP=/aws/cloud-agent/bootstrap \
    CLOUD_AGENT_DEV_USER=dev \
    CLOUD_AGENT_SSM_PREFIX=/cloud-agent \
    "$CLI" "$@"
}

help="$(run_cli --help)"
for command in up down status shell attach logs bootstrap secrets repos init plan apply destroy; do
  printf '%s' "$help" | grep -q "$command" || fail "help does not list $command"
done

out="$(run_cli up)"
printf '%s' "$out" | grep -q 'aws ec2 start-instances' || fail "up did not print start-instances"
printf '%s' "$out" | grep -q 'aws ssm start-session' || fail "up did not print the attach command"

out="$(run_cli down)"
printf '%s' "$out" | grep -q 'aws ec2 stop-instances' || fail "down did not print stop-instances"

out="$(run_cli shell)"
printf '%s' "$out" | grep -q 'aws ssm start-session' || fail "shell did not print start-session"
printf '%s' "$out" | grep -q 'bash' || fail "shell did not start a login shell"
if printf '%s' "$out" | grep -q 'tmux'; then
  fail "shell used tmux"
fi

out="$(run_cli attach)"
printf '%s' "$out" | grep -q 'aws ssm start-session' || fail "attach did not print start-session"
printf '%s' "$out" | grep -q 'tmux' || fail "attach did not use tmux"

out="$(run_cli provider)"
printf '%s' "$out" | grep -q '^aws$' || fail "provider did not print aws"

out="$(run_cli status)"
printf '%s' "$out" | grep -q 'instance: i-test' || fail "status did not print the instance"
printf '%s' "$out" | grep -q 'state:' || fail "status did not print the state"
printf '%s' "$out" | grep -q 'ssm:' || fail "status did not print the SSM state"

out="$(run_cli logs)"
printf '%s' "$out" | grep -q 'aws logs tail' || fail "logs did not print aws logs tail"

out="$(run_cli bootstrap)"
printf '%s' "$out" | grep -q 'aws ssm send-command' || fail "bootstrap did not print send-command"

out="$(run_cli secrets push)"
printf '%s' "$out" | grep -q 'github-token' || fail "secrets push did not name the GitHub parameter"
printf '%s' "$out" | grep -q 'opencode-auth' || fail "secrets push did not name the OpenCode parameter"
if printf '%s' "$out" | grep -Eq 'ghp_|github_pat_'; then
  fail "secrets push printed a token"
fi

out="$(run_cli repos sync 'https://github.com/example/repo.git')"
printf '%s' "$out" | grep -q 'aws ssm put-parameter' || fail "repos sync did not print put-parameter"
printf '%s' "$out" | grep -q 'aws ssm send-command' || fail "repos sync did not rerun bootstrap"

out="$(run_cli init)"
printf '%s' "$out" | grep -q 'aws s3api create-bucket' || fail "init did not print create-bucket"
printf '%s' "$out" | grep -q 'init' || fail "init did not print terraform init"

out="$(run_cli plan)"
printf '%s' "$out" | grep -q 'plan' || fail "plan did not print terraform plan"

out="$(run_cli apply)"
printf '%s' "$out" | grep -q 'apply' || fail "apply did not print terraform apply"

out="$(run_cli destroy)"
printf '%s' "$out" | grep -q 'destroy' || fail "destroy did not print terraform destroy"

if run_cli unknown-command >/dev/null 2>&1; then
  fail "unknown command succeeded"
fi

if env CLOUD_AGENT_PROVIDER=gcp CLOUD_AGENT_DRY_RUN=1 "$CLI" status >/dev/null 2>&1; then
  fail "unknown provider succeeded"
fi

if [ -x "$INIT" ]; then
  out="$(env CLOUD_AGENT_DRY_RUN=1 CLOUD_AGENT_AWS_REGION=ap-southeast-1 "$INIT")"
  printf '%s' "$out" | grep -q 'aws s3api create-bucket' || fail "init-state did not print create-bucket"
  if [ -e "$ROOT/infra/terraform/aws/backend.hcl" ]; then
    fail "init-state wrote backend.hcl in dry-run mode"
  fi
else
  fail "init-state.sh is not executable"
fi

printf 'cloud-agent tests passed\n'
