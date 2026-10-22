# Development Setup

One repo for AI coding tool configuration, with a hard boundary between work and personal contexts.

The folder and repository are named `development-setup` (hyphenated) because spaces in paths make shell tooling fragile.

## What this gives you

| Context | Harness | Config location | Launcher | Firstmate home |
| --- | --- | --- | --- | --- |
| Work | Claude Code | `~/.claude-work` via `CLAUDE_CONFIG_DIR` | `claude-work` | `fm-work` |
| Personal | OpenCode V2 | `~/.config/opencode` | `opencode` / `opencode-personal` | `fm-personal` |

The separation is deliberate:

- Work credentials, history, plugins, settings, and firstmate state never mix with personal ones.
- Personal OpenCode stays the default `opencode` command.
- Work Claude Code uses its own config directory, so `/login` in one profile cannot affect the other.
- Firstmate gets a separate operational home per context, so projects, backlogs, and crew state do not cross the boundary.

## Repo layout

```text
development-setup/
├── install.sh                  # dispatch: personal | work | skills | firstmate | tools | all | doctor
├── bootstrap.sh                # personal setup in one command
├── profiles/
│   ├── opencode-personal/      # global OpenCode config, agents, commands
│   └── claude-work/            # work Claude settings, agents, commands
├── shared/
│   └── skills/stow/            # vendored firstmate stow skill (MIT)
├── infra/
│   ├── bootstrap/              # cloud-init, entrypoint, bootstrap scripts
│   └── terraform/aws/          # single-instance AWS stack
├── scripts/
│   ├── cloud-agent             # operator CLI for the cloud box
│   ├── init-state.sh           # create the Terraform state bucket
│   ├── providers/aws.sh        # AWS adapter for cloud-agent
│   ├── install-personal.sh
│   ├── install-work.sh
│   ├── install-skills.sh
│   ├── install-firstmate.sh
│   ├── install-nono.sh
│   ├── install-serena.sh
│   ├── doctor.sh
│   ├── lib.sh
│   └── shell/                  # claude-work, opencode-personal, fm-personal, fm-work
├── tests/
│   ├── bootstrap-test.sh
│   └── cloud-agent-test.sh
└── docs/
    ├── architecture.md
    ├── agent-tools.md
    ├── cloud-agent.md
    ├── personal-opencode.md
    ├── work-claude.md
    ├── firstmate.md
    └── skills.md
```

## Quick start (personal machine)

```sh
cd ~/projects/development-setup

./install.sh personal      # link OpenCode config into ~/.config/opencode
./install.sh skills        # pstack, stow, and simple-english for OpenCode
./install.sh firstmate     # clone firstmate, create personal FM_HOME, install launchers

./doctor.sh
opencode
```

`bootstrap.sh` runs the three install steps and then the doctor:

```sh
./bootstrap.sh
```

The installers are idempotent. Existing regular files are moved to
`~/.local/state/development-setup/backups/<timestamp>/` before a symlink replaces them.
Existing symlinks are replaced without a backup.

## Optional agent tools

The personal profile can use three optional agent tools. nono runs OpenCode
inside an OS sandbox. Serena adds semantic code navigation. Context7 adds
current library documentation.

```sh
./install.sh tools
```

`install.sh tools` installs nono and Serena, then runs the doctor. The personal
configuration already contains the Context7 entry. The command does not need a
Context7 key. See [Agent tools](docs/agent-tools.md) for context cost, removal,
and limits.

## Cloud coding agent (optional)

The repo can provision one personal AWS box for overnight work. The box uses SSM
only, has no inbound ports, starts manually, and stops at 07:00
`Asia/Ho_Chi_Minh`. It reuses the same OpenCode and firstmate setup as the local
machine.

The stack needs AWS CLI v2, the AWS Session Manager plugin, Terraform 1.10 or
newer, and a personal AWS account. The first apply is an operator action. The
full runbook is in [Cloud coding agent](docs/cloud-agent.md).

```sh
cp infra/terraform/aws/terraform.tfvars.example infra/terraform/aws/terraform.tfvars
# Edit alert_email, git_user_name, and git_user_email first.
./scripts/cloud-agent init
./scripts/cloud-agent secrets push   # before the first boot
./scripts/cloud-agent plan
./scripts/cloud-agent apply
./scripts/cloud-agent up
```

At 8 hours a night, compute costs about 98 USD per month; disk and public IPv4
push the total above 100 USD. The 100 USD budget alerts, but it is not a hard
cap. OpenCode v2 provider auth is not copied by `secrets push`; sign in once on
the box with `opencode auth login` if you use a paid model.

## Quick start (work machine)

Install Claude Code first, then:

```sh
git clone <this-repo> ~/projects/development-setup
cd ~/projects/development-setup

./install.sh work          # ~/.claude-work + claude-work wrapper + plugins
./install.sh skills --target work
./install.sh firstmate --work

claude-work                # first run: sign in with the work account
./doctor.sh
```

`install.sh work` installs the Claude plugins `superpowers@claude-plugins-official`
and `pstack@cursor-plugins`, and links the local `stow` skill. If the work machine
does not allow third-party plugins, remove those lines from
`scripts/install-work.sh` and keep the repo-managed commands and settings.

## Daily use

```sh
opencode                   # personal coding
opencode-personal          # same thing, explicit name
fm-personal                # personal firstmate (OpenCode primary)

claude-work                # work Claude Code, isolated config
fm-work                    # work firstmate (Claude Code primary)
```

Useful skills and commands:

- `/poteto-mode <task>` — pstack's rigorous workflow router.
- `/review` — read-only reviewer subagent.
- `/ship` — verify, fix, and commit locally without pushing.
- `/handoff` — compact the session into a handoff note.
- `/stow` — save durable session knowledge through the stow skill.
- `simple-english` — rewrite docs or replies in plain English.
- `/update-skills` — update pstack, stow, and simple-english, then run the doctor.

## Safety rules

- This repo contains configuration and infrastructure code. It must never contain
  credentials, tokens, `.env` files, session history, or firstmate state.
- The cloud box is for personal use only. Never put work credentials, work
  repositories, or employer data on it.
- `CLAUDE_CONFIG_DIR` isolates work Claude Code. The work profile is not linked into
  `~/.claude`.
- Firstmate homes live under `~/.local/share/firstmate/`, outside this repo.
- `install-work.sh` does not bypass corporate policy. If your organization manages
  Claude Code settings, managed settings still win.
- Review third-party skills and plugins before use. The installers pin Superpowers
  to `v7.0.0`; pstack follows its main branch.
- Context7 is a remote service. Prompts and library queries leave the machine
  when the agent uses it.
- nono is a sandbox. It lowers risk but does not prove that a command is safe.

## Updating

```sh
./install.sh personal      # re-link after changing profile files
./install.sh skills        # update pstack, stow, and simple-english
./install.sh firstmate     # create/repair the home and launchers (does not pull)
./install.sh tools         # reinstall pinned nono and upgrade Serena
git -C ~/projects/firstmate pull --ff-only
```

Use firstmate's `/updatefirstmate` from inside a firstmate session for its supported
update path.

## Documentation

- [Architecture and boundaries](docs/architecture.md)
- [Agent tools](docs/agent-tools.md)
- [Cloud coding agent](docs/cloud-agent.md)
- [Personal OpenCode profile](docs/personal-opencode.md)
- [Work Claude Code profile](docs/work-claude.md)
- [Firstmate](docs/firstmate.md)
- [Skills and plugins](docs/skills.md)
