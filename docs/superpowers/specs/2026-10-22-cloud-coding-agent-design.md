# Cloud coding agent: single scheduled box

Date: 2026-10-22
Status: approved
Branch: `feat/cloud-agent`

## Intent

Give the personal OpenCode + firstmate setup a night-shift twin in AWS. The
operator starts one machine before bed, queues work in firstmate, detaches, and
reviews branches and pull requests in the morning. The machine stops itself at a
fixed morning hour so a forgotten session cannot run all day.

This is a remote development box, not a new agent runtime. The value is that the
existing local workflow keeps working after the laptop sleeps.

## Why now

Overnight agent work needs a machine that stays awake, keeps its caches, and can
survive a dropped connection. A laptop cannot provide that. The local
`development-setup` repo already installs OpenCode, firstmate, pstack, stow,
simple-english, and Superpowers; the cloud box should reuse those installers
instead of growing a second configuration system.

## Goals

- Start, stop, attach, and check status with one small CLI.
- Run the same OpenCode + firstmate + pstack + stow + simple-english +
  Superpowers setup as the local personal profile.
- Keep repositories, worktrees, package caches, and firstmate state between
  nights on encrypted EBS storage.
- Allow no inbound network access. Administrative access goes through AWS
  Systems Manager Session Manager.
- Keep credentials out of the repo, user data, Terraform state, and shell
  history.
- Enforce an automatic morning stop, a maximum runtime after each boot, and a
  monthly AWS budget alarm.
- Make bootstrap reproducible and idempotent, so a failed first boot can be
  retried without rebuilding the instance.

## Non-goals

- Multiple users or teams.
- Running untrusted code or third-party pull requests. A single box is a shared
  trust boundary.
- Per-task container or microVM isolation. That is a later Fargate or AgentCore
  step if the trust model changes.
- GPU compute or self-hosted models.
- Work repositories or work credentials. This box is personal only.
- A bespoke task queue in v1. Firstmate owns task state.
- High availability or crash recovery of a running model turn. A failed boot,
  reboot, or host maintenance ends the running agents. Firstmate's durable state
  and git worktrees survive; the operator resumes manually.
- Spot compute in v1. Spot termination would delete the root volume unless a
  separate persistent data volume and a reattach path exist.
- GCP, Azure, or DigitalOcean adapters in v1. The design keeps a provider seam,
  but each new cloud needs its own lifecycle, access, secret, storage, and
  scheduling implementation.

## Constraints

- AWS account with billing enabled. Region is a variable; default
  `ap-southeast-1` for latency from Vietnam, with `us-east-1` as the cheaper
  alternative.
- Graviton ARM64 compute. CPU only.
- Ubuntu 24.04 LTS arm64.
- Terraform 1.10 or newer and AWS provider 6.x.
- The operator machine currently has no AWS CLI, no Terraform, no `gh` login,
  and no OpenCode auth. Those are one-time prerequisites, not part of the
  running box.
- Personal GitHub only. No work identity, tokens, or repositories.
- Secrets live in SSM Parameter Store as SecureString values. Terraform never
  owns a secret value.

## Decisions

These are the calls made in this design. The operator can override any of them
before implementation.

### Compute

- Default instance: `m7g.2xlarge`, 8 vCPU, 32 GiB memory. Enough for two or three
  concurrent OpenCode agents plus Node or Python builds.
- Root volume: 100 GiB gp3, encrypted. Increase with a variable if repositories
  and caches outgrow it.
- Purchase model: On-Demand only in v1. Spot is deferred because a Spot
  interruption terminates the instance by default, which also deletes the root
  volume. A later Spot design needs a separate persistent data volume, a
  reattach-on-boot path, and a recovery path for a terminated instance ID.
- AMI: latest Ubuntu 24.04 arm64 image from Canonical, resolved through a data
  source. AMI changes are ignored after creation so a routine plan does not
  replace a stateful box. Operating system patches come from unattended
  upgrades and an occasional deliberate rebuild.

### Network and access

- A dedicated VPC with one public subnet, an internet gateway, and a route
  table. The instance gets an auto-assigned public IPv4 address for outbound
  traffic only.
- Security group has no ingress rules. Egress allows TCP 80 and 443 to the
  internet, DNS to the VPC resolver on port 53, and NTP to the Amazon Time Sync
  address `169.254.169.123` on UDP 123. Package installs, model APIs, SSM, and
  clock sync all depend on these rules.
- No Elastic IP. The address changes when the instance stops, and nothing
  depends on it because access uses the instance ID through SSM.
- Access is SSM Session Manager only in v1. Tailscale can be added later if the
  terminal experience over SSM is poor. SSM keeps the access path inside IAM and
  avoids a third-party account.
- The SSM session opens a shell for the `dev` user, then attaches to a tmux
  session named `main`. Detaching leaves the agent running.

### Identity and secrets

- EC2 instance profile. No AWS access keys on disk.
- Role permissions: `AmazonSSMManagedInstanceCore`, read access to the bootstrap
  object in S3, read/write access to the artifact prefix, write access to one
  CloudWatch log group, read access to SSM parameters under `/cloud-agent/*`,
  and `ec2:StopInstances` scoped to its own instance ID for the max-runtime
  timer.
- IMDSv2 required, hop limit 1.
- GitHub authentication for v1 reuses the operator's `gh auth token`, pushed to
  SSM by `cloud-agent secrets push`. The token is an OAuth token with broad
  `repo` scope, which is acceptable for a single-user personal box but not for a
  shared one. A fine-grained PAT or GitHub App installation token is the later
  hardening step.
- OpenCode v2 stores provider auth in
  `~/.local/share/opencode/opencode.db`. The operator CLI copies a legacy
  `~/.local/share/opencode/auth.json` into SSM as a base64 SecureString only
  when that file exists. The box restores it with mode 0600. If it does not
  exist, the operator runs `opencode auth login` once inside tmux. The free
  model may work without auth; the design does not assume that.
- Secrets are fetched at bootstrap time, never embedded in user data or
  Terraform state. A re-run of `cloud-agent bootstrap` refreshes them.

### Bootstrap

- Terraform packages the repository with `archive_file`, uploads the tarball to
  an S3 bootstrap prefix, and passes only the object key and checksum in user
  data.
- Cloud-init installs base packages, creates the `dev` user, enables the SSM
  agent, and writes a readiness marker after the bootstrap service succeeds.
- A systemd oneshot service runs `bootstrap.sh` as `dev`. It downloads the
  bundle, verifies the checksum, and runs the existing `install.sh personal`,
  `install.sh skills`, and `install.sh firstmate` steps.
- The bootstrap installs Node 24, OpenCode, GitHub CLI, tmux, git, ripgrep, fd,
  build tools, Docker, and the firstmate toolchain. It writes a log to
  `/var/log/cloud-agent/bootstrap.log` and streams it to CloudWatch.
- The bootstrap is idempotent. Re-running it repairs links and tools without
  recreating the instance.
- GitHub credentials are installed before firstmate starts. OpenCode v2
  provider auth is a one-time manual login on the box. The box is considered
  ready when bootstrap finishes and `/var/lib/cloud-agent/ready` exists; the
  marker does not prove that every model provider is signed in.
- Firstmate's OpenCode away mode uses its away daemon, not the supervision host.
  The supervision host needs a Claude engine, which would cross into the work
  profile. The daemon injects escalations into the tmux pane that runs
  `fm-personal`, so that TUI must stay alive for the night.
- After `install.sh firstmate`, bootstrap clones the repositories in the `repos`
  list into `$FM_HOME/projects/<name>`. The list is empty by default. If it is
  empty, the first night needs one interactive clone and firstmate project
  registration inside tmux. Repositories are cloned over HTTPS with the GitHub
  credential helper configured from the pushed token.
- Firstmate does not auto-start after a cold boot. The tmux session and away
  daemon are gone after a reboot. On the next attach, the operator starts
  `fm-personal` again. The durable state and worktrees are still on disk; an
  in-flight model turn is not resumed.

### Lifecycle

- The instance is started manually with `cloud-agent up`. No nightly start
  schedule by default, because starting a machine on a night with no work is
  waste.
- An EventBridge Scheduler rule stops the instance at 07:00
  `Asia/Ho_Chi_Minh` every day. The timezone and hour are variables. This is a
  hard stop: `StopInstances`, not a graceful drain. In-flight tasks can be
  interrupted. Workers must commit and push working branches during the run.
- A systemd timer stops the instance after `max_runtime_hours` (default 10) from
  each boot. The instance role gets `ec2:StopInstances` scoped to its own
  instance ID. This bounds a session that starts after 07:00 and would otherwise
  run until the next morning.
- A monthly AWS Budget with alerts at 50, 80, and 100 percent of a default
  $100 cap. The cap is a variable. At 8 hours a night, compute alone is about
  98 USD per month; disk and public IPv4 push the total above 100 USD. The
  budget is a guard, not a hard cap.
- No automatic start schedule in v1. An optional start schedule can be added
  later for a fixed nightly window.

### State and tooling

- Terraform state lives in S3 with native S3 locking (`use_lockfile = true`).
  `scripts/init-state.sh` creates a versioned, encrypted bucket and writes a
  gitignored `backend.hcl`.
- The repo does not need to be published to GitHub. The bootstrap bundle comes
  from S3. This keeps the setup self-contained and avoids a second remote.
- The operator CLI is a Bash script at `scripts/cloud-agent`. It uses the AWS
  CLI and Terraform outputs. No custom service or Lambda.

### Provider portability

V1 targets AWS only. The provider seam is a command contract, not a framework.
`scripts/cloud-agent` dispatches to `scripts/providers/<provider>.sh`, and that
adapter implements `up`, `down`, `status`, `shell`, `logs`, `bootstrap`,
`secrets push`, and `repos sync`. Provider-specific Terraform lives under
`infra/terraform/<provider>/`. The bootstrap, firstmate home, and tmux workflow
stay provider-neutral.

A second provider is a new Terraform root, a new adapter script, and a mapping
table. It is not a rewrite of the agent setup. The hard parts are not Terraform.
They are access, secrets, scheduling, and persistent storage:

| Concern | AWS v1 | GCP | Azure | DigitalOcean |
| --- | --- | --- | --- | --- |
| Compute | EC2 | Compute Engine | Virtual Machines | Droplets |
| Shell access | SSM Session Manager | IAP TCP forwarding | Bastion or Entra ID SSH | SSH |
| Secrets | SSM SecureString | Secret Manager | Key Vault | 1Password or SOPS |
| Scheduling | EventBridge Scheduler | Cloud Scheduler | Logic Apps or Automation | External cron or API |
| Object storage | S3 | Cloud Storage | Blob Storage | Spaces |
| State | S3 backend | GCS backend | AzureRM backend | Spaces or local |

The seam stays cheap because no code outside the adapter knows about SSM,
EventBridge, or S3. Do not build the other adapters until a second provider is
actually needed. A provider-neutral access plane such as Tailscale and a
provider-neutral secret store such as SOPS would remove two of the four hard
differences, but they add their own dependency and setup cost. That is a later
decision.

## Architecture

```text
operator laptop
  ├─ scripts/cloud-agent up|down|status|shell|attach|logs|bootstrap|secrets|repos
  │     └─ AWS CLI ── SSM StartSession / StartInstances / StopInstances
  │
  └─ Terraform ── VPC, EC2, EBS, IAM, S3, CloudWatch, Scheduler, Budget

AWS account
  ├─ VPC 10.42.0.0/16
  │    └─ public subnet 10.42.1.0/24
  │         └─ EC2 m7g.2xlarge, On-Demand
  │              ├─ 100 GiB gp3, encrypted
  │              ├─ no inbound security-group rules
  │              ├─ SSM agent outbound to AWS
  │              ├─ dev user + tmux main + firstmate
  │              ├─ away daemon under /afk
  │              └─ max-runtime timer (10 h after boot)
  ├─ S3: bootstrap bundle + morning artifacts
  ├─ CloudWatch Logs: /cloud-agent (14-day retention)
  ├─ EventBridge Scheduler: hard stop at 07:00 Asia/Ho_Chi_Minh
  └─ AWS Budget: monthly cap + alerts
```

### Startup flow

1. `cloud-agent up` reads the instance ID from Terraform output.
2. It calls `ec2:StartInstances` and polls `ssm:DescribeInstanceInformation`
   until the instance is online.
3. On first boot, it waits for the readiness marker. On later boots, the marker
   persists on EBS and the wait is short.
4. It starts an SSM session as `dev` and attaches tmux session `main`.
5. The operator runs `fm-personal`, queues tasks, and enters away mode with
   `/afk --spend <workers> <instructions>`. `--spend` sets the maximum number of
   concurrent away workers, not a dollar amount. The AWS budget covers dollars.
6. The operator detaches from tmux. The OpenCode TUI and firstmate away daemon
   keep running on the box.

### Reboot and host maintenance

A reboot or an AWS host-maintenance event kills the tmux session, the TUI, and
the away daemon. Firstmate's state, worktrees, and git branches stay on EBS. On
the next `cloud-agent up`, the operator starts `fm-personal` again and checks
firstmate's durable state. V1 does not auto-start the agent after a cold boot.

### Morning flow

1. The scheduler stops the instance at 07:00, or the max-runtime timer stops it
   after 10 hours.
2. The operator runs `cloud-agent up`, attaches, and reviews branches, commits,
   and pull requests.
3. Work that must survive a hard stop or a reboot is pushed to GitHub during the
   run, not only at the end. The operator also checks for uncommitted changes in
   the firstmate worktrees before cleaning them up.

## Data shapes

### Instance configuration

Terraform variables, not runtime state:

- `aws_region`, `instance_type`, `root_volume_gb`
- `max_runtime_hours`, `stop_hour`, `timezone`
- `monthly_budget_usd`, `alert_email`
- `project_name`, `dev_user`, `git_user_name`, `git_user_email`
- `repos`: list of Git URLs to clone into `$FM_HOME/projects`

### Bootstrap manifest

Written by Terraform, consumed by cloud-init:

- `bundle_key`: S3 object key for the repository tarball
- `bundle_sha256`: checksum
- `log_group`: CloudWatch log group name
- `repos`: list of Git URLs, also written to `/etc/cloud-agent/repos.json`
- `ready_marker`: `/var/lib/cloud-agent/ready`

### Secret references

SSM parameter names, never values in Terraform state:

- `/cloud-agent/github-token` (SecureString)
- `/cloud-agent/opencode-auth` (SecureString, base64 legacy `auth.json`; OpenCode
  v2 provider auth in `opencode.db` is not copied)

### Task state

No new schema in v1. Firstmate owns tasks under
`~/.local/share/firstmate/personal/`. Worktrees are created by treehouse. The
unit of review is a git branch or pull request.

### Repo list

The `repos` variable is a list of Git URLs. Bootstrap derives the directory name
from the URL and clones into `$FM_HOME/projects/<name>`. If the list is empty,
the operator clones one repository inside tmux on the first night and registers
it with firstmate. A failed clone is logged and does not block the rest of
bootstrap.

## Security model

- No inbound ports. The only administrative path is SSM, authorized by IAM.
- The instance role can read only the bootstrap object, the artifact prefix, the
  log group, and `/cloud-agent/*` parameters. It can call `ec2:StopInstances`
  only on its own instance ID, for the max-runtime timer.
- EBS is encrypted at rest. IMDSv2 is required.
- Secrets are never written to user data, Terraform state, the repo, or shell
  history. They are fetched at bootstrap and stored with mode 0600.
- The GitHub token is a personal OAuth token in v1. It is revocable from GitHub
  and replaceable with `cloud-agent secrets push`. Rotate it if the box is
  rebuilt for someone else or if the token leaks.
- The box can reach the public internet for package installs and model APIs. A
  compromised agent can exfiltrate data. That is acceptable only for the
  operator's own repositories. Untrusted code requires per-task isolation.
- Away mode uses firstmate's OpenCode daemon. The supervision host is not
  enabled because its only verified engine is Claude, and the work Claude
  profile is out of scope. `/afk --spend` caps concurrent workers, not dollars;
  the AWS budget is the dollar guard.
- CloudTrail is account-level and is a prerequisite, not part of this stack.
- Budget alarms and the morning stop are cost controls, not security controls.

## Cost model

Assumptions: 8 hours a night, 30 nights, On-Demand, `us-east-1` prices, October
2026.

| Item | Monthly |
| --- | ---: |
| `m7g.2xlarge` compute, 240 h | ~$78 |
| 100 GiB gp3 | ~$8 |
| Public IPv4 while running | ~$1 |
| CloudWatch Logs and S3 | ~$3 |
| **Estimated total** | **~$90/month** |

At 20 nights instead of 30, the compute cost is about two thirds of the table
above. Model tokens are billed separately and will often exceed compute. The
$100 default budget is a guardrail, not a prediction.

Spot is not included in v1. A future Spot design must first add a separate
persistent data volume and a recovery path, because Spot termination deletes the
root volume by default.

## Failure modes and recovery

- **Hard stop at 07:00.** The instance stops immediately. In-flight model turns
  die. Committed branches and pushed work survive. The operator checks each
  worktree for uncommitted changes before cleanup. A graceful drain is later
  work; firstmate has no drain command in v1.
- **Reboot or host maintenance.** tmux, the TUI, and the away daemon die. Start
  `fm-personal` again after the box is back. Durable state and worktrees survive.
- **Max-runtime stop.** The systemd timer stops the instance 10 hours after
  boot. This is the same hard stop as 07:00, but it also bounds a session started
  after 07:00.
- **SSM never comes online.** Check the instance status, security-group egress,
  DNS resolution, and the SSM agent. The fallback is the EC2 serial console,
  which is enabled only if the operator opts in.
- **Bootstrap fails.** `cloud-agent bootstrap` re-runs the systemd unit through
  SSM RunCommand. Logs are in `/var/log/cloud-agent/bootstrap.log` and
  CloudWatch.
- **Missing or expired credentials.** `cloud-agent secrets push` refreshes the
  SSM parameters; `cloud-agent bootstrap` reinstalls them.
- **Disk full.** Increase `root_volume_gb` and grow the filesystem, or prune
  worktrees and package caches. A CloudWatch alarm on disk is a later addition.
- **Runaway instance.** The morning stop, the max-runtime timer, and the budget
  alarm bound the damage. `cloud-agent down` is always available.
- **Region capacity.** If the instance type is unavailable, change
  `instance_type` or region. The bootstrap is region-independent.

## Implementation outline

1. `infra/terraform/aws/`: VPC, security group, IAM role and profile, S3
   buckets, CloudWatch log group, EC2 instance, EventBridge Scheduler stop rule,
   budget, outputs.
2. `infra/bootstrap/cloud-init.yaml`: base packages, `dev` user, SSM agent,
   bootstrap unit, max-runtime timer, readiness marker.
3. `infra/bootstrap/bootstrap.sh`: download bundle, verify checksum, install
   tools, restore secrets, run existing installers, clone the `repos` list,
   write marker.
4. `scripts/cloud-agent` and `scripts/providers/aws.sh`: `up`, `down`, `status`,
   `shell`, `attach`, `logs`, `bootstrap`, `secrets push`, `repos sync`,
   `destroy`.
5. `scripts/init-state.sh`: create the S3 state bucket and `backend.hcl`.
6. `docs/cloud-agent.md`: operator guide with the one-time setup, nightly
   workflow, cost notes, and teardown.
7. Tests: `terraform fmt -check`, `terraform validate`, `shellcheck` where
   available, `bash -n`, and a dry-run mode for the CLI. Real verification
   requires an AWS account and is listed in the acceptance criteria.

## Acceptance criteria

- `terraform fmt -check` and `terraform validate` pass.
- `terraform plan` shows only the intended resources; no secret values appear in
  the plan or state.
- First `cloud-agent up` reaches an SSM session and a tmux prompt in under 10
  minutes; later starts take under 90 seconds.
- `./doctor.sh` on the box reports no failures other than the expected work
  profile absence.
- `fm-personal` starts, runs one small task in a worktree, and pushes a branch.
- `/afk --spend 2 <instructions>` enters away mode, and the daemon survives
  detaching the SSM session.
- The `repos` list clones into `$FM_HOME/projects`; an empty list leaves a clear
  first-night setup step in the operator guide.
- `cloud-agent down` stops the instance; the console shows no compute charges
  while stopped.
- The max-runtime timer stops the instance after the configured hours.
- Security group has no ingress rules; IMDSv2 is required; EBS is encrypted.
- The stop schedule and budget alarm exist.
- `terraform destroy` removes all billable resources except the state bucket.

## Open questions for the operator

1. **AWS account and region.** Is there an existing AWS account with billing
   enabled, and which region should the box live in? Default:
   `ap-southeast-1`.
2. **Repositories.** Which Git URLs should the box clone into
   `$FM_HOME/projects` on first boot? Default: empty, with one interactive
   clone on the first night.
3. **Budget.** Is $100/month the right alarm cap? Default: $100.
4. **GitHub auth.** Reuse the local `gh auth token` for v1, or create a
   fine-grained PAT now? Default: reuse the local token.
5. **Access and schedule.** SSM only, and a hard stop at 07:00
   `Asia/Ho_Chi_Minh` with a 10-hour maximum runtime. Confirm or override.

## What is left to the builder

- Exact Terraform module layout and resource names.
- Exact Ubuntu AMI filter and package list.
- Whether cloud-init or a systemd unit owns each bootstrap step.
- CLI ergonomics and error messages.
- Test harness for the CLI without an AWS account.
- The precise IAM policy document.
- How to rotate the GitHub token without rebuilding the instance.
- How to drain in-flight work before the 07:00 stop in a later version.
- How to add a persistent data volume and Spot recovery in a later version.

## Rollout

1. Install AWS CLI v2 and Terraform 1.10+ on the operator machine.
2. Configure AWS credentials with MFA and create the state bucket.
3. Apply the network, IAM, storage, and compute stack.
4. Run `cloud-agent secrets push`, then `cloud-agent up`.
5. Clone or register the selected repositories and run one small task overnight.
6. Review it in the morning and record the actual cost after one week. Decide on
   Spot only after a persistent-volume design exists.
