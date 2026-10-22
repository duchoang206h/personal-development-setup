# Cloud coding agent

The cloud coding agent is one AWS EC2 instance for overnight personal work. It
runs the same OpenCode and firstmate setup as the local machine. The laptop can
sleep while the agent keeps working.

The stack is implemented. A real AWS apply is still an operator step. This
machine has no AWS credentials, so the Terraform plan and apply are not run here.

## What the stack creates

- One `m7g.2xlarge` Ubuntu 24.04 arm64 instance in `ap-southeast-1`.
- One 100 GiB encrypted gp3 root volume.
- One VPC, one public subnet, and one internet gateway for outbound traffic.
- One security group with no inbound rules.
- One EC2 instance role for SSM, S3, CloudWatch Logs, SSM Parameter Store, and
  self-stop.
- One S3 bucket for the bootstrap bundle and morning artifacts.
- One CloudWatch log group for bootstrap logs.
- One EventBridge Scheduler schedule for the 07:00 stop.
- One monthly AWS Budget for the whole account.

The instance uses On-Demand capacity. It has no SSH key pair and no public SSH
port. SSM Session Manager is the only administrative path.

## Defaults

- Region: `ap-southeast-1`.
- Start: manual with `cloud-agent up`.
- Hard stop: 07:00 `Asia/Ho_Chi_Minh` every day.
- Maximum runtime: 10 hours after each boot.
- Repositories: empty list. Clone one repository manually on the first night.
- Budget: 100 USD per month for the whole AWS account.
- Secret storage: SSM SecureString parameters under `/cloud-agent/`.

Change a default in `infra/terraform/aws/terraform.tfvars`. Do not commit that
file. If you change `aws_region`, keep the file in the standard location.
`cloud-agent init` reads the region from that file when
`CLOUD_AGENT_AWS_REGION` is unset, then falls back to `AWS_REGION`.

Terraform does not replace a running instance when user data changes. Changes
to `max_runtime_hours`, `dev_user`, `timezone`, or `opencode_version` do not
update an existing box by themselves. To change `opencode_version`, edit
`/etc/cloud-agent/env` inside the box and run `cloud-agent bootstrap`. Changing
the Terraform variable alone does not rewrite that file on an existing
instance. For the other settings, replace the instance.

## Cost

The `m7g.2xlarge` instance costs about 0.41 USD per hour in `ap-southeast-1`.
At 8 hours a night and 30 nights, compute costs about 98 USD per month. The
100 GiB gp3 disk costs about 8 USD per month. A public IPv4 address adds about
1 USD for 240 running hours. The total is about 107 USD per month before other
charges.

The 100 USD budget is a guard, not a hard cap. AWS sends alerts at 50, 80, and
100 percent when you set `alert_email`. The budget covers all resources in the
account, not only this box. If 100 USD is a hard target, use a smaller instance
type, lower `max_runtime_hours`, or accept fewer running hours.

## Security limits

The box is for personal use only. Do not put work credentials, work
repositories, or employer data on it.

The box can reach the public internet for package installs and model APIs. A
compromised agent can send data out. Use the box only for your own repositories.
Untrusted code needs a separate isolation design.

The GitHub token is a personal OAuth token. You can revoke it from GitHub. Push a
new token with `cloud-agent secrets push` after a leak or a rotation.

CloudTrail is an account-level prerequisite. This stack does not create it.

## Before you start

You need these tools on the operator machine:

- AWS CLI v2 with credentials for your personal AWS account.
- The AWS Session Manager plugin on `PATH`. The AWS CLI v2 does not include it.
  Install it from the AWS documentation for your operating system.
- Terraform 1.10 or newer.
- Python 3 for the CLI JSON helper.
- GitHub CLI with a personal login. Run `gh auth login` and `gh auth status`.
- `curl` and `git`.

You need an AWS account with billing enabled. The account must allow the
resources in the "What the stack creates" list.

## First deployment

Run these commands from the repository root.

1. Create the Terraform variables file.

   ```sh
   cp infra/terraform/aws/terraform.tfvars.example \
     infra/terraform/aws/terraform.tfvars
   ```

2. Edit `infra/terraform/aws/terraform.tfvars`. Set `alert_email`,
   `git_user_name`, and `git_user_email`. Keep `repos = []` for the first night.

3. Create the state bucket and initialize Terraform.

   ```sh
   ./scripts/cloud-agent init
   ```

   The command creates a versioned and encrypted S3 bucket for state. It writes
   `infra/terraform/aws/backend.hcl`. That file stays local.

4. Push the personal GitHub token before the first boot.

   ```sh
   ./scripts/cloud-agent secrets push
   ```

   The command reads `gh auth token` and, when present,
   `~/.local/share/opencode/auth.json`. It stores them as SecureString
   parameters and does not print the values. OpenCode v2 stores provider auth
   in `~/.local/share/opencode/opencode.db`; this command does not copy that
   file. Sign in once on the box with `opencode auth login` if you use a paid
   model. The EBS root volume keeps that login.

   If you skip this step, bootstrap logs a warning and private clones fail.
   The readiness marker still means "bootstrap finished"; it does not mean
   every model provider is signed in.

5. Review the plan.

   ```sh
   ./scripts/cloud-agent plan
   ```

6. Apply the stack. Terraform asks for approval before it creates resources.

   ```sh
   ./scripts/cloud-agent apply
   ```

7. Start the box.

   ```sh
   ./scripts/cloud-agent up
   ```

   The first boot installs packages and runs the bootstrap service. The command
   waits for SSM and for the readiness marker. The marker is
   `/var/lib/cloud-agent/ready`. If the marker is late, the command attaches
   anyway.

8. Inside the tmux session, start firstmate.

   ```sh
   fm-personal
   ```

9. Queue work and enter away mode.

   ```text
   /afk --spend 2 <instructions>
   ```

   `--spend` limits the number of concurrent away workers. It is not a dollar
   limit.

10. Detach from tmux with `Ctrl-b d`. The box keeps running.

## Morning review

The schedule stops the box at 07:00. The maximum runtime timer can stop it
earlier. Start the box again to review the work.

```sh
./scripts/cloud-agent up
```

Inside tmux, review branches, commits, and pull requests. Push work that must
survive a hard stop during the run, not only at the end.

Stop the box when you finish.

```sh
./scripts/cloud-agent down
```

## Daily commands

```sh
./scripts/cloud-agent status
./scripts/cloud-agent logs
./scripts/cloud-agent bootstrap
./scripts/cloud-agent down
```

`status` shows the instance state, the SSM ping status, and the log group.
`logs` follows the CloudWatch bootstrap log. `bootstrap` reruns the bootstrap
service. The bootstrap steps are safe to run again.

Stop the box before `cloud-agent apply` when you change bootstrap files. The
bundle and its checksum are separate objects, so a running box can read the new
bundle before the new checksum is visible.

## Change secrets

Run `cloud-agent secrets push` after a GitHub token rotation. Then run
`cloud-agent bootstrap` so the box reads the new token. If you also changed
OpenCode provider auth, run `opencode auth login` inside the box.

```sh
./scripts/cloud-agent secrets push
./scripts/cloud-agent bootstrap
```

OpenCode v2 does not use `auth.json` for provider credentials. The `secrets
push` command only copies that file when it already exists.

## Change repositories

The first night uses `repos = []`. Clone one repository inside tmux and register
it with firstmate. To add repositories from the operator machine, run:

```sh
./scripts/cloud-agent repos sync https://github.com/you/project.git
```

The command updates `/cloud-agent/repos` and reruns bootstrap. Bootstrap clones
each URL into
`~/.local/share/firstmate/personal/projects/<name>`. A failed clone does not
stop the other clones.

Use HTTPS URLs. The security group does not allow SSH, so `git@...` and
`ssh://...` URLs are rejected.

With no URL, `repos sync` keeps the current list and reruns bootstrap. If the
instance is stopped, the command updates the parameter when URLs are given and
tells you to start the box and run bootstrap. It does not start the instance.

## Troubleshooting

If `up` stops before starting the instance and reports
`session-manager-plugin is required`, install the AWS Session Manager plugin.
The AWS CLI does not include it.

If `status` shows `ssm: Unknown`, wait two to three minutes. The SSM agent starts
after cloud-init. If the status stays unknown, make sure that the instance
profile has `AmazonSSMManagedInstanceCore` and that the SSM agent is running.

If `up` attaches before bootstrap finishes, read the log inside the box.

```sh
sudo journalctl -u cloud-agent-bootstrap
sudo tail -f /var/log/cloud-agent/bootstrap.log
```

If bootstrap reports a checksum mismatch, stop the box, upload the current bundle,
and update the checksum. Run `./scripts/cloud-agent apply`, then start the box
and run `./scripts/cloud-agent bootstrap`.

If `secrets push` fails, run `gh auth login` and try again. The command needs a
valid personal GitHub login.

If the budget does not send email, set `alert_email` in
`infra/terraform/aws/terraform.tfvars` and run `./scripts/cloud-agent apply`.

If Terraform cannot find an Ubuntu 24.04 arm64 AMI, use a region that provides
that image. The default region is `ap-southeast-1`.

If `m7g.2xlarge` is not available, change `instance_type` in
`infra/terraform/aws/terraform.tfvars` and run `./scripts/cloud-agent apply`.

If `./scripts/cloud-agent apply` fails because the state bucket is missing, run
`./scripts/cloud-agent init` again.

## Destroy

The destroy command removes the instance, network, S3 bucket, schedule, budget,
and Terraform-managed SSM parameters. It asks Terraform for approval.

```sh
./scripts/cloud-agent destroy
```

The state bucket stays. The two secret parameters stay. Remove them by hand if
you no longer need them.

```sh
aws ssm delete-parameter --name /cloud-agent/github-token
aws ssm delete-parameter --name /cloud-agent/opencode-auth
```

To remove the state bucket, delete every object version and delete marker first.
Use the bucket name from `infra/terraform/aws/backend.hcl`. The bucket is
versioned, so `aws s3 rb --force` leaves the versions behind and fails with
`BucketNotEmpty`. Use the S3 console or a version-aware cleanup, then delete the
empty bucket.

## Limits

This version supports AWS only. GCP, Azure, and DigitalOcean are not implemented.
The box does not start the agent after a reboot. The operator starts
`fm-personal` again inside tmux.

OpenCode v2 provider auth is not copied by `cloud-agent secrets push`. Sign in
once on the box with `opencode auth login`; the encrypted root volume keeps that
login across stops.

The box does not provide inbound OpenCode Web access. The only administrative
path is SSM.
