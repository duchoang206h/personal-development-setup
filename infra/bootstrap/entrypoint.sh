#!/usr/bin/env bash
# Fetch the bootstrap bundle from S3, verify its checksum, unpack it, and run
# the in-repo bootstrap script. This runs as root from systemd.
set -euo pipefail

ENV_FILE="${CLOUD_AGENT_ENV_FILE:-/etc/cloud-agent/env}"
LOG_DIR="/var/log/cloud-agent"
LOG_FILE="$LOG_DIR/entrypoint.log"

log() { printf '[%s] %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*"; }
die() { log "ERROR: $*"; exit 1; }

load_env() {
  [ -r "$ENV_FILE" ] || die "missing $ENV_FILE"
  # shellcheck disable=SC1090
  source "$ENV_FILE"
  : "${AWS_REGION:?AWS_REGION is required}"
  : "${BUNDLE_BUCKET:?BUNDLE_BUCKET is required}"
  : "${BUNDLE_KEY:?BUNDLE_KEY is required}"
  : "${BOOTSTRAP_SHA256_PARAM:?BOOTSTRAP_SHA256_PARAM is required}"
  : "${DEV_USER:?DEV_USER is required}"
  : "${READY_MARKER:?READY_MARKER is required}"
}

verify_sha256() {
  local file="$1" expected="$2" actual
  actual="$(sha256sum "$file" | awk '{print $1}')"
  if [ "$actual" != "$expected" ]; then
    log "checksum mismatch: expected $expected, got $actual"
    return 1
  fi
  return 0
}

download_bundle() {
  local dest="$1"
  aws s3 cp "s3://${BUNDLE_BUCKET}/${BUNDLE_KEY}" "$dest" --region "$AWS_REGION"
}

expected_sha256() {
  aws ssm get-parameter \
    --name "$BOOTSTRAP_SHA256_PARAM" \
    --query 'Parameter.Value' \
    --output text \
    --region "$AWS_REGION"
}

unpack_bundle() {
  local archive="$1" dest="$2"
  install -d -o "$DEV_USER" -g "$DEV_USER" "$dest"
  unzip -oq "$archive" -d "$dest"
  chown -R "$DEV_USER:$DEV_USER" "$dest"
}

main() {
  mkdir -p "$LOG_DIR"
  # Keep journald output and a file for the bootstrap log upload.
  exec > >(tee -a "$LOG_FILE") 2>&1
  load_env

  local tmp expected archive repo_dir
  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT
  archive="$tmp/bundle.zip"
  repo_dir="/home/${DEV_USER}/development-setup"

  log "Fetching bootstrap bundle s3://${BUNDLE_BUCKET}/${BUNDLE_KEY}"
  download_bundle "$archive"
  expected="$(expected_sha256)"
  if [ -z "$expected" ] || [ "$expected" = "None" ]; then
    die "empty bootstrap checksum"
  fi
  verify_sha256 "$archive" "$expected" || die "bootstrap bundle checksum failed"

  log "Unpacking bundle into $repo_dir"
  unpack_bundle "$archive" "$repo_dir"

  log "Running bootstrap as root"
  exec "$repo_dir/infra/bootstrap/bootstrap.sh"
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  main "$@"
fi
