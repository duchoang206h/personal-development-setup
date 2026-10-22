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

[ "$(printf 'opencode v2.1.2\n' | normalize_version)" = "2.1.2" ] || fail "version parser did not strip the product name"
[ "$(printf '2.1.2\n' | normalize_version)" = "2.1.2" ] || fail "version parser changed a plain version"

python3 -c 'import yaml' >/dev/null 2>&1 || fail "PyYAML is required for bootstrap tests"

python3 - "$ROOT" "$TMP" <<'PY'
from pathlib import Path
import os
import re
import subprocess
import sys
import yaml

root = Path(sys.argv[1])
tmp = Path(sys.argv[2])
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
for block in doc["runcmd"]:
    if not block.lstrip().startswith("("):
        raise SystemExit("runcmd block is not isolated in a subshell")
    if "set -euo pipefail" not in block:
        raise SystemExit("runcmd block is missing strict mode")
if "OnBootSec=10h" not in template:
    raise SystemExit("maximum runtime timer missing")

snap_block = doc["runcmd"][2]
if "if ! snap list aws-cli" not in snap_block:
    raise SystemExit("AWS CLI snap install is not guarded")
if "if ! snap list amazon-ssm-agent" not in snap_block:
    raise SystemExit("SSM agent snap install is not guarded")
if "snap install aws-cli --classic" not in snap_block:
    raise SystemExit("AWS CLI snap install missing")
if "snap install amazon-ssm-agent --classic" not in snap_block:
    raise SystemExit("SSM agent snap install missing")

# Run the snap block with stubs. The installed case must not reinstall either snap.
bin_dir = tmp / "bin"
bin_dir.mkdir()
snap_stub = bin_dir / "snap"
snap_stub.write_text(
    "#!/usr/bin/env bash\n"
    "case \"${1:-}\" in\n"
    "  list) exit \"${SNAP_LIST_RC:-0}\" ;;\n"
    "  install) printf 'install %s\\n' \"$*\" >> \"${STUB_LOG:?}\" ;;\n"
    "  wait) ;;\n"
    "  *) ;;\n"
    "esac\n"
)
systemctl_stub = bin_dir / "systemctl"
systemctl_stub.write_text("#!/usr/bin/env bash\nprintf 'systemctl %s\\n' \"$*\" >> \"${STUB_LOG:?}\"\n")
ln_stub = bin_dir / "ln"
ln_stub.write_text("#!/usr/bin/env bash\nprintf 'ln %s\\n' \"$*\" >> \"${STUB_LOG:?}\"\n")
for stub in (snap_stub, systemctl_stub, ln_stub):
    stub.chmod(0o755)

block_path = tmp / "snap-block.sh"
block_path.write_text(snap_block)
env = os.environ.copy()
env["PATH"] = f"{bin_dir}:{env['PATH']}"
env["STUB_LOG"] = str(tmp / "snap-installed.log")

env["SNAP_LIST_RC"] = "0"
subprocess.run(["bash", str(block_path)], check=True, env=env)
installed_log = (tmp / "snap-installed.log").read_text()
if "install " in installed_log:
    raise SystemExit("snap block reinstalled an already-installed snap")

env["SNAP_LIST_RC"] = "1"
env["STUB_LOG"] = str(tmp / "snap-missing.log")
subprocess.run(["bash", str(block_path)], check=True, env=env)
missing_log = (tmp / "snap-missing.log").read_text()
if "install aws-cli --classic" not in missing_log:
    raise SystemExit("snap block did not install the AWS CLI")
if "install amazon-ssm-agent --classic" not in missing_log:
    raise SystemExit("snap block did not install the SSM agent")

storage = (root / "infra/terraform/aws/storage.tf").read_text()
match = re.search(r"excludes\s*=\s*\[(.*?)\]", storage, re.S)
if not match:
    raise SystemExit("archive excludes not found")
excludes = set(re.findall(r'"([^"]+)"', match.group(1)))
required_excludes = {
    ".env",
    ".env.*",
    "**/.env",
    "**/.env.*",
    "*.pem",
    "**/*.pem",
    "*.key",
    "**/*.key",
    ".credentials*",
    "**/.credentials*",
    "credentials.json",
    "**/credentials.json",
    "auth.json",
    "**/auth.json",
    "*.db",
    "**/*.db",
    "history.jsonl",
    "**/history.jsonl",
    "sessions",
    "sessions/**",
    "**/sessions",
    "**/sessions/**",
    "projects",
    "projects/**",
    "**/projects",
    "**/projects/**",
    "cache",
    "cache/**",
    "**/cache",
    "**/cache/**",
    "backups",
    "backups/**",
    "**/backups",
    "**/backups/**",
    "settings.local.json",
    "**/settings.local.json",
    "*.local.json",
    "**/*.local.json",
}
missing_excludes = required_excludes - excludes
if missing_excludes:
    raise SystemExit(f"archive excludes missing secret/local patterns: {sorted(missing_excludes)}")
PY

printf 'bootstrap tests passed\n'
