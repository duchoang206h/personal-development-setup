# Cloud coding agent implementation plan

Date: 2026-10-22
Spec: `docs/superpowers/specs/2026-10-22-cloud-coding-agent-design.md`
Branch: `feat/cloud-agent`
Status: implemented; real AWS apply pending

## Goal

Implement the approved single-instance AWS cloud coding box: Terraform, bootstrap,
and a small operator CLI. The local OpenCode + firstmate workflow must keep
working on the box after the laptop sleeps.

This plan delivers code and local validation. It does not apply the stack to a
real AWS account. The first real `terraform plan` and `terraform apply` need AWS
credentials, AWS CLI v2, and Terraform 1.10 or newer on the operator machine.

## Approved defaults

- Region: `ap-southeast-1`.
- Instance: one `m7g.2xlarge`, On-Demand only, Ubuntu 24.04 arm64.
- Disk: 100 GiB gp3, encrypted.
- Repositories: empty list (`repos = []`). Clone the first repo manually after
  the first boot.
- Budget: 100 USD per month, alerts at 50, 80, and 100 percent when an alert
  email is set.
- GitHub auth: push the existing `gh auth token` to SSM SecureString.
- Access: SSM Session Manager only. No inbound ports, no key pair, no public
  SSH.
- Start: manual.
- Hard stop: 07:00 `Asia/Ho_Chi_Minh`.
- Maximum runtime: 10 hours from boot.
- Providers: AWS only in v1. GCP, Azure, and DigitalOcean are deferred.

## Global constraints

- Keep the provider seam: Terraform lives in `infra/terraform/aws/`; the CLI
  adapter lives in `scripts/providers/aws.sh`. No other provider is implemented.
- Never commit credentials, Terraform state, plans, `backend.hcl`, or
  `terraform.tfvars`.
- Shell scripts use `#!/usr/bin/env bash` and `set -euo pipefail`.
- Terraform uses AWS provider `~> 6.0`, archive provider `~> 2.4`, and
  `required_version >= 1.10.0`.
- Use `terraform fmt -check -recursive` and `terraform validate` as the local
  infrastructure checks.
- Prefer small commits, one per task. Do not force-push.

## File map

```text
infra/
├── bootstrap/
│   ├── bootstrap.sh             # runs inside the box as root
│   ├── cloud-init.yaml.tftpl    # first-boot user data
│   ├── entrypoint.sh            # fetch, verify, unpack bundle, run bootstrap
│   └── max-runtime-stop.sh      # stop this instance after the runtime limit
└── terraform/aws/
    ├── backend.tf               # empty S3 backend, configured by backend.hcl
    ├── versions.tf              # Terraform and provider versions
    ├── providers.tf             # AWS provider and default tags
    ├── variables.tf             # approved defaults and overrides
    ├── locals.tf                # names, AMI lookup, bundle paths
    ├── network.tf               # VPC, public subnet, IGW, route table
    ├── security.tf              # no-ingress security group
    ├── iam.tf                   # instance role, scheduler role, policies
    ├── storage.tf               # S3 bucket, bundle upload, SSM parameters
    ├── compute.tf               # EC2 instance and user data
    ├── scheduling.tf            # 07:00 stop schedule
    ├── budget.tf                # monthly budget and alerts
    ├── outputs.tf               # CLI-facing outputs
    └── terraform.tfvars.example # documented overrides

scripts/
├── cloud-agent                  # command dispatcher
├── init-state.sh                # create S3 state bucket and backend.hcl
└── providers/aws.sh             # AWS adapter

tests/
├── bootstrap-test.sh            # pure-function tests for bootstrap helpers
└── cloud-agent-test.sh          # dry-run CLI tests

docs/
└── cloud-agent.md               # operator runbook
```

## Task 0: local validation tools

Not committed. Install Terraform 1.10 or newer on the operator machine. The
current machine has no Terraform or AWS CLI.

1. Download the Terraform Linux amd64 zip from `releases.hashicorp.com` into
   `~/.local/bin`.
2. Verify `terraform version` reports 1.10 or newer.
3. Run `terraform init -backend=false` in `infra/terraform/aws/` after Task 1.
4. Commit `.terraform.lock.hcl`; do not commit `.terraform/`.

The CLI tests use fake or dry-run commands. A real AWS CLI is only needed for
`terraform plan`, `terraform apply`, and live CLI commands.

## Task 1: Terraform foundation and network

**Files**
- `.gitignore`
- `infra/terraform/aws/backend.tf`
- `infra/terraform/aws/versions.tf`
- `infra/terraform/aws/providers.tf`
- `infra/terraform/aws/variables.tf`
- `infra/terraform/aws/locals.tf`
- `infra/terraform/aws/network.tf`
- `infra/terraform/aws/security.tf`
- `infra/terraform/aws/terraform.tfvars.example`

**Steps**
1. Add Terraform ignores to `.gitignore`:
   `**/.terraform/*`, `*.tfstate`, `*.tfstate.*`, `*.tfplan`, `crash.log`,
   `infra/terraform/aws/backend.hcl`, and
   `infra/terraform/aws/terraform.tfvars`.
2. `backend.tf` declares `terraform { backend "s3" {} }`.
3. `versions.tf` sets `required_version = ">= 1.10.0"` and requires
   `hashicorp/aws ~> 6.0` and `hashicorp/archive ~> 2.4`.
4. `providers.tf` configures AWS with `var.aws_region` and default tags:
   `Project`, `ManagedBy = "terraform"`, and `Environment = "personal"`.
5. `variables.tf` defines the approved defaults: `aws_region`,
   `project_name = "cloud-agent"`, `instance_type = "m7g.2xlarge"`,
   `root_volume_gb = 100`, `max_runtime_hours = 10`, `stop_hour = 7`,
   `timezone = "Asia/Ho_Chi_Minh"`, `monthly_budget_usd = 100`,
   `alert_email = ""`, `repos = []`, `dev_user = "dev"`, and network CIDRs.
6. `locals.tf` defines the name prefix, common tags, VPC CIDR
   `10.42.0.0/16`, and public subnet CIDR `10.42.1.0/24`.
7. `network.tf` creates one VPC, one public subnet with auto-assigned public
   IPv4, an internet gateway, a public route table, and a route association.
8. `security.tf` creates a security group with no ingress rules. Egress allows
   HTTPS 443 and HTTP 80 to `0.0.0.0/0`, DNS 53 UDP/TCP to the VPC resolver,
   and NTP 123 UDP to `169.254.169.123`.
9. Add `terraform.tfvars.example` with comments for every override. Do not
   create a real `terraform.tfvars`.
10. Run:
    `terraform fmt -recursive`
    `terraform init -backend=false`
    `terraform validate`
11. Commit: `feat(cloud): add AWS Terraform foundation`.

**Test**

```sh
cd infra/terraform/aws
terraform fmt -check -recursive
terraform validate
```

## Task 2: compute, storage, IAM, scheduler, and budget

**Files**
- `infra/terraform/aws/iam.tf`
- `infra/terraform/aws/storage.tf`
- `infra/terraform/aws/compute.tf`
- `infra/terraform/aws/scheduling.tf`
- `infra/terraform/aws/budget.tf`
- `infra/terraform/aws/outputs.tf`

**Steps**
1. Add data sources for the caller identity, current region, the latest Ubuntu
   24.04 arm64 AMI, and the AWS-managed SSM KMS key:
   - AMI owner `099720109477`, name filter
     `ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-arm64-server-*`,
     architecture `arm64`, `most_recent = true`.
   - KMS key `alias/aws/ssm`.
2. Create one private S3 bucket named
   `${var.project_name}-${account_id}-${var.aws_region}`. Enable versioning,
   AES256 server-side encryption, public-access block, and ownership controls.
3. Add an `archive_file` data source that zips the repository root. Exclude
   `.git/**`, `.serena/**`, `.terraform/**`, `*.tfstate*`, `backend.hcl`,
   `terraform.tfvars`, `node_modules/**`, and `dist/**`. Output to
   `infra/terraform/aws/.terraform/bootstrap.zip`.
4. Upload two objects:
   - `bootstrap/entrypoint.sh` from `infra/bootstrap/entrypoint.sh`.
   - `bootstrap/development-setup.zip` from the archive.
5. Create SSM parameters:
   - `/cloud-agent/bootstrap-sha256` as a String containing the bundle SHA256.
   - `/cloud-agent/repos` as a String containing `jsonencode(var.repos)`.
6. Create the instance IAM role and instance profile. Attach
   `AmazonSSMManagedInstanceCore`. Add an inline policy that allows:
   - `s3:GetObject` on the bootstrap prefix.
   - `s3:PutObject` and `s3:GetObject` on the artifacts prefix.
   - `logs:CreateLogStream` and `logs:PutLogEvents` on the log group.
   - `ssm:GetParameter`, `ssm:GetParameters`, and
     `ssm:GetParametersByPath` on `/cloud-agent/*`.
   - `kms:Decrypt` on the SSM managed key.
   - `ec2:StopInstances` on this instance.
7. Create the EC2 instance:
   - Latest Ubuntu AMI, `var.instance_type`, public subnet, instance profile.
   - Root volume `var.root_volume_gb` GiB, `gp3`, encrypted, delete on
     termination.
   - IMDSv2 required, hop limit 1.
   - `user_data` rendered from `cloud-init.yaml.tftpl`.
   - `user_data_replace_on_change = false`; ignore later AMI changes.
   - `depends_on` the S3 objects and SSM parameters so first boot can read them.
8. Create the CloudWatch log group `/aws/cloud-agent/bootstrap`, retention
   `var.log_retention_days` (default 14).
9. Create an EventBridge Scheduler schedule:
   - `schedule_expression = "cron(0 ${var.stop_hour} * * ? *)"`.
   - `schedule_expression_timezone = var.timezone`.
   - Target `arn:aws:scheduler:::aws-sdk:ec2:stopInstances`.
   - Input `jsonencode({ InstanceIds = [aws_instance.this.id] })`.
   - Scheduler execution role with `ec2:StopInstances` on the instance.
10. Create the monthly AWS Budget for the whole account. Use
    `time_period_start = "2026-01-01_00:00"`,
    `time_period_end = "2087-06-15_00:00"`. Add 50, 80, and 100 percent
    ACTUAL notifications only when `var.alert_email` is non-empty.
11. Outputs:
    `instance_id`, `aws_region`, `log_group_name`, `artifact_bucket`,
    `bootstrap_bucket`, `ssm_parameter_prefix`, `stop_schedule_name`, and
    `budget_name`.
12. Run `terraform fmt -check -recursive` and `terraform validate`.
13. Commit: `feat(cloud): add AWS compute, storage, and schedules`.

**Test**

```sh
cd infra/terraform/aws
terraform fmt -check -recursive
terraform validate
```

No `terraform plan` in this environment; it needs real AWS credentials and the
AMI/KMS data sources.

## Task 3: bootstrap and cloud-init

**Files**
- `infra/bootstrap/cloud-init.yaml.tftpl`
- `infra/bootstrap/entrypoint.sh`
- `infra/bootstrap/bootstrap.sh`
- `infra/bootstrap/max-runtime-stop.sh`
- `tests/bootstrap-test.sh`

**Steps**
1. Write `entrypoint.sh` with testable functions and a `main` guard:
   - Source `/etc/cloud-agent/env`.
   - Read `/cloud-agent/bootstrap-sha256` with AWS CLI.
   - Download `s3://$BUNDLE_BUCKET/$BUNDLE_KEY` to a temporary directory.
   - Compare `sha256sum` with the SSM value; fail on mismatch.
   - Unpack with `unzip -oq` into `/home/dev/development-setup`.
   - `chown -R dev:dev`.
   - Exec `infra/bootstrap/bootstrap.sh`.
2. Write `bootstrap.sh` to run as root and be idempotent:
   - Log to `/var/log/cloud-agent/bootstrap.log`.
   - Restore the GitHub token from SSM and run
     `gh auth login --with-token` and `gh auth setup-git` as `dev`.
   - Restore the OpenCode auth file from base64 into
     `/home/dev/.local/share/opencode/auth.json` with mode 0600.
   - Run `./install.sh personal`, `./install.sh skills`, and
     `./install.sh firstmate` as `dev` with `sudo -H -u dev`.
   - Best-effort install the firstmate tools with
     `fm-bootstrap.sh install tasks-axi quota-axi gh-axi chrome-devtools-axi treehouse no-mistakes`.
   - Read `/cloud-agent/repos`, clone missing repos, and fetch existing ones.
     A failed repo logs an error and does not abort the rest.
   - Write `/var/lib/cloud-agent/ready`.
   - Push the log tail to the CloudWatch log group.
   - Keep pure helpers (`verify_sha256`, `repo_name`, `json_repo_list`) testable
     by sourcing the script.
3. Write `max-runtime-stop.sh`:
   - Get the instance ID through IMDSv2.
   - Call `aws ec2 stop-instances` in `$AWS_REGION`.
4. Write `cloud-init.yaml.tftpl`:
   - Create `dev`, add `sudo` and `docker`, lock the password.
   - Install base packages: git, curl, unzip, tmux, ripgrep, fd-find,
     build-essential, python3, python3-venv, jq, rsync, docker.io, snapd,
     ca-certificates, gnupg, lsb-release, less, htop, tree.
   - Install Node 24 from NodeSource.
   - Install AWS CLI v2 and the SSM agent with snap.
   - Write `/etc/cloud-agent/env` and `/usr/local/bin/cloud-agent-max-runtime-stop`.
   - Write `cloud-agent-bootstrap.service` and
     `cloud-agent-max-runtime.timer` (`OnBootSec = var.max_runtime_hours h`).
   - Download the entrypoint from S3, chmod it, enable the timer, and start the
     bootstrap service.
5. Write `tests/bootstrap-test.sh` to source `entrypoint.sh` and test
   `verify_sha256` for a matching and a mismatching hash. Test `repo_name`
   trims `.git` and uses the last path component.
6. Run `bash -n` on all new shell files, then run the test.
7. Commit: `feat(cloud): add bootstrap and cloud-init`.

**Test**

```sh
bash -n infra/bootstrap/entrypoint.sh
bash -n infra/bootstrap/bootstrap.sh
bash -n infra/bootstrap/max-runtime-stop.sh
bash tests/bootstrap-test.sh
```

## Task 4: CLI, AWS adapter, and state bucket

**Files**
- `scripts/cloud-agent`
- `scripts/providers/aws.sh`
- `scripts/init-state.sh`
- `tests/cloud-agent-test.sh`

**Steps**
1. Write the failing CLI test first. It must cover:
   - `--help` lists `up`, `down`, `status`, `shell`, `attach`, `logs`,
     `bootstrap`, `secrets push`, `repos sync`, `init`, `plan`, `apply`, and
     `destroy`.
   - `CLOUD_AGENT_DRY_RUN=1` prints `aws ec2 start-instances` for `up` and the
     SSM attach command.
   - `down` prints `aws ec2 stop-instances`.
   - `status` prints the instance state and SSM ping.
   - `logs` prints `aws logs tail`.
   - `bootstrap` prints `aws ssm send-command`.
   - `secrets push` in dry-run never prints a token.
   - `repos sync` in dry-run prints the parameter update and bootstrap call.
   - An unknown provider fails with a clear message.
   - An unknown command exits non-zero.
2. Write `scripts/cloud-agent`:
   - Resolve `REPO_ROOT`.
   - Source `scripts/lib.sh` for `die`, `warn`, and `have`.
   - Read `CLOUD_AGENT_PROVIDER` (default `aws`) and source
     `scripts/providers/${CLOUD_AGENT_PROVIDER}.sh`.
   - Dispatch functions named `cmd_<command>`.
   - In dry-run mode, never execute a mutating command and never print secrets.
3. Write `scripts/providers/aws.sh`:
   - Helpers: `tf`, `tf_output`, `instance_id`, `aws_region`,
     `log_group_name`, `run`, `ssm_attach`, `wait_for_ssm`.
   - Allow test overrides: `CLOUD_AGENT_INSTANCE_ID`,
     `CLOUD_AGENT_AWS_REGION`, and `CLOUD_AGENT_LOG_GROUP`.
   - Implement `cmd_up`, `cmd_down`, `cmd_status`, `cmd_shell`, `cmd_attach`,
     `cmd_logs`, `cmd_bootstrap`, `cmd_secrets`, `cmd_repos`, `cmd_init`,
     `cmd_plan`, `cmd_apply`, and `cmd_destroy`.
   - `cmd_secrets push` reads `gh auth token` and the local OpenCode auth file,
     writes each to a 0600 temporary JSON file, and calls
     `aws ssm put-parameter --cli-input-json file://...`. It never passes a
     secret on the command line.
   - `cmd_repos sync` accepts zero or more repo URLs. With no URLs, it keeps
     the current `/cloud-agent/repos` value; with URLs, it writes a JSON array.
     Then it calls `cmd_bootstrap`.
   - `cmd_init` runs `scripts/init-state.sh` and
     `terraform init -backend-config=backend.hcl`.
   - `cmd_plan` and `cmd_apply` pass `-var-file=terraform.tfvars` when present.
4. Write `scripts/init-state.sh`:
   - Require `aws`.
   - Use `AWS_REGION` or `ap-southeast-1`.
   - Get the account ID with `aws sts get-caller-identity`.
   - Use `CLOUD_AGENT_STATE_BUCKET` or
     `cloud-agent-tfstate-${account_id}-${region}`.
   - Create the bucket when missing, with the correct LocationConstraint.
   - Enable versioning, AES256 encryption, public-access block, and ownership
     controls.
   - Write `infra/terraform/aws/backend.hcl` with `bucket`, `key`
     `cloud-agent/terraform.tfstate`, `region`, `encrypt = true`, and
     `use_lockfile = true`.
   - Support `CLOUD_AGENT_DRY_RUN=1` to print commands without calling AWS.
5. Run the test until it passes, then run `bash -n` on the three scripts.
6. Commit: `feat(cloud): add cloud-agent CLI and state setup`.

**Test**

```sh
bash tests/cloud-agent-test.sh
bash -n scripts/cloud-agent
bash -n scripts/providers/aws.sh
bash -n scripts/init-state.sh
```

## Task 5: operator docs, links, and final verification

**Files**
- `docs/cloud-agent.md`
- `README.md`
- `docs/superpowers/specs/2026-10-22-cloud-coding-agent-design.md`
- `.gitignore` (verify only)

**Steps**
1. Write `docs/cloud-agent.md`:
   - Cost and security summary.
   - One-time prerequisites: AWS credentials, AWS CLI v2, Terraform 1.10+,
     `gh auth login`.
   - `./scripts/init-state.sh`, `./scripts/cloud-agent init`, `plan`, `apply`.
   - `./scripts/cloud-agent secrets push`.
   - `./scripts/cloud-agent up`, then `tmux` and `/afk`.
   - Morning review with `status` and `logs`.
   - `bootstrap`, `repos sync`, `down`, and `destroy`.
   - Troubleshooting: SSM not online, bootstrap checksum mismatch, budget,
     stopping the box, and the empty `repos` default.
   - Explicit note: this PR does not deploy; the first apply is an operator
     action.
2. Update `README.md` repo layout and documentation links with the new
   `infra/`, `scripts/cloud-agent`, and `docs/cloud-agent.md` entries.
3. Change the design status from `draft for approval` to `approved` and update
   its branch line to `feat/cloud-agent`.
4. Run the full verification:
   - `terraform fmt -check -recursive`
   - `terraform validate`
   - `bash tests/cloud-agent-test.sh`
   - `bash tests/bootstrap-test.sh`
   - `bash -n` on every new or changed shell script
   - `git diff --check`
   - `git status --short` shows no state, secrets, or generated archives.
5. Commit: `docs(cloud): document the cloud coding agent`.

## Acceptance criteria

- Terraform formats and validates locally.
- The CLI dry-run tests pass without AWS credentials.
- Bootstrap helper tests pass.
- No credentials, tokens, Terraform state, plans, `backend.hcl`, or
  `terraform.tfvars` are committed.
- The design and operator docs match the approved defaults.
- The branch is pushed to `origin` and a PR is opened into `main` as a draft
  until a real AWS apply is verified.

## Out of scope

- Applying the stack to a real AWS account.
- GCP, Azure, or DigitalOcean adapters.
- Cross-region failover, multi-instance fleets, or autoscaling.
- Remote OpenCode Web access or inbound networking.
- Automated first-night repo cloning; `repos = []` is intentional.
