#!/usr/bin/env bash
# Unit tests for bootstrap helpers that do not need AWS or root.
set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fail() {
  printf 'FAIL: %s\n' "$*" >&2
  exit 1
}

# shellcheck disable=SC1091
source "$ROOT/infra/bootstrap/entrypoint.sh"

printf 'bundle' > "$TMP/bundle"
expected="$(sha256sum "$TMP/bundle" | awk '{print $1}')"
verify_sha256 "$TMP/bundle" "$expected" || fail "matching checksum was rejected"
if verify_sha256 "$TMP/bundle" "0000000000000000000000000000000000000000000000000000000000000000"; then
  fail "mismatching checksum was accepted"
fi

# shellcheck disable=SC1091
source "$ROOT/infra/bootstrap/bootstrap.sh"

[ "$(repo_name 'https://github.com/example/repo.git')" = "repo" ] || fail "repo_name did not strip .git"
[ "$(repo_name 'https://github.com/example/repo/')" = "repo" ] || fail "repo_name did not strip trailing slash"
[ "$(repo_name 'repo')" = "repo" ] || fail "repo_name changed a plain name"

if python3 -c 'import yaml' >/dev/null 2>&1; then
  python3 - "$ROOT" <<'PY'
from pathlib import Path
import sys
import yaml

root = Path(sys.argv[1])
template = (root / "infra/bootstrap/cloud-init.yaml.tftpl").read_text()
max_script = (root / "infra/bootstrap/max-runtime-stop.sh").read_text()
indented = "\n".join("      " + line for line in max_script.splitlines())
template = template.replace("${indent(6, max_runtime_stop)}", indented)

values = {
    "timezone": "Asia/Ho_Chi_Minh",
    "dev_user": "dev",
    "aws_region": "ap-southeast-1",
    "bundle_bucket": "example-bucket",
    "bundle_key": "bootstrap/development-setup.zip",
    "entrypoint_key": "bootstrap/entrypoint.sh",
    "bootstrap_sha256_param": "/cloud-agent/bootstrap-sha256",
    "repos_param": "/cloud-agent/repos",
    "git_identity_param": "/cloud-agent/git-identity",
    "github_token_param": "/cloud-agent/github-token",
    "opencode_auth_param": "/cloud-agent/opencode-auth",
    "log_group_name": "/aws/cloud-agent/bootstrap",
    "ready_marker": "/var/lib/cloud-agent/ready",
    "max_runtime_hours": "10",
    "opencode_version": "2.1.2",
    "repos_json": "[]",
}
for key, value in values.items():
    template = template.replace("${" + key + "}", value)

if "${" in template:
    raise SystemExit("unrendered Terraform placeholder remains")

doc = yaml.safe_load(template)
if doc["users"][0]["name"] != "dev":
    raise SystemExit("dev user missing")
paths = {entry["path"] for entry in doc["write_files"]}
required = {
    "/etc/cloud-agent/env",
    "/etc/cloud-agent/repos.json",
    "/usr/local/bin/cloud-agent-max-runtime-stop",
    "/etc/systemd/system/cloud-agent-bootstrap.service",
    "/etc/systemd/system/cloud-agent-max-runtime.timer",
}
missing = required - paths
if missing:
    raise SystemExit(f"missing write_files paths: {sorted(missing)}")
if len(doc["runcmd"]) != 4:
    raise SystemExit("unexpected runcmd count")
if "OnBootSec=10h" not in template:
    raise SystemExit("maximum runtime timer missing")
PY
else
  printf 'skip: PyYAML is not installed; cloud-init YAML not parsed\n'
fi

printf 'bootstrap tests passed\n'
