# Development Setup

One repo for AI coding tool configuration, with a hard boundary between work and personal contexts.

The folder and repository are named `development-setup` (hyphenated) because spaces in paths make shell tooling fragile.

## What this gives you

| Context | Harness | Config location | Launcher | Firstmate home |
| --- | --- | --- | --- | --- |
| Work | Claude Code | `~/.claude-work` via `CLAUDE_CONFIG_DIR` | `claude-work` | `fm-work` |
| Personal | OpenCode V2 | `~/.config/opencode` | `opencode` / `opencode-personal` | `fm-personal` |
| Personal | DeepSeek Harness (superagent) | `~/.dsh/profiles/superagent` | `dsh-superagent` | — |

The separation is deliberate:

- Work credentials, history, plugins, settings, and firstmate state never mix with personal ones.
- Personal OpenCode stays the default `opencode` command.
- Work Claude Code uses its own config directory, so `/login` in one profile cannot affect the other.
- Firstmate gets a separate operational home per context, so projects, backlogs, and crew state do not cross the boundary.
- The DSH superagent profile keeps its own state directory and acts through the agent's own GitHub account, never yours.

## Repo layout

```text
development-setup/
├── install.sh                  # dispatch: personal | work | skills | firstmate | dsh | tools | all | doctor
├── bootstrap.sh                # personal setup in one command
├── profiles/
│   ├── opencode-personal/      # global OpenCode config, agents, commands
│   ├── dsh-superagent/         # DSH profile machine-config template
│   └── claude-work/            # work Claude settings, agents, commands
├── shared/
│   └── skills/                 # vendored stow (MIT) and redshift-guide skills
├── scripts/
│   ├── install-personal.sh
│   ├── install-work.sh
│   ├── install-skills.sh
│   ├── install-firstmate.sh
│   ├── install-dsh.sh
│   ├── install-nono.sh
│   ├── install-serena.sh
│   ├── install-claude-tools.sh
│   ├── doctor.sh
│   ├── lib.sh
│   ├── versions.sh             # pinned plugins, skills, and tool versions
│   ├── sync-settings.py        # merges required work settings
│   ├── detach-profiles.sh      # separates old linked profiles before an update
│   ├── check-plugin.py         # checks a plugin against its pin
│   ├── check-profile-files.sh  # guards profiles/ against stray files
│   └── shell/                  # claude-work, opencode-personal, fm-personal, fm-work, dsh-superagent
├── tests/smoke.sh              # offline installer tests
└── docs/
    ├── architecture.md
    ├── agent-tools.md
    ├── personal-opencode.md
    ├── work-claude.md
    ├── firstmate.md
    ├── dsh-superagent.md
    ├── per-project-skills.md
    └── skills.md
```

## Quick start (personal machine)

```sh
cd ~/projects/development-setup

./install.sh personal      # link OpenCode config into ~/.config/opencode
./install.sh skills        # pstack, Trail of Bits, stow, and simple-english for OpenCode
./install.sh firstmate     # clone the private firstmate fork, create personal FM_HOME, install launchers

./doctor.sh
opencode
```

`bootstrap.sh` runs the three install steps and then the doctor:

```sh
./bootstrap.sh
```

The installers are idempotent. Existing files, and symlinks
that point outside this repo, are moved to
a new directory in `~/.local/state/development-setup/backups/` before they are
replaced. Identical files and symlinks into this repo need no backup. **If you are
updating an older install, read [Before you pull](docs/work-claude.md#before-you-pull)
first.**

## Optional agent tools

The personal profile can use three optional agent tools. nono runs OpenCode
inside an OS sandbox. Serena adds semantic code navigation. Context7 adds
current library documentation.

```sh
./install.sh tools
```

`install.sh tools` installs nono and Serena, registers Serena and Context7 with
the default Claude Code profile, and with the work profile if it is installed, then
runs the doctor. The personal
configuration already contains the Context7 entry. The command does not need a
Context7 key. See [Agent tools](docs/agent-tools.md) for context cost, removal,
and limits.

## Optional: DeepSeek Harness superagent

The personal context can also run a DeepSeek Harness bundle that acts as a
proactive agent for one GitHub repository.

```sh
./install.sh dsh
dsh-superagent start
```

The installer clones the bundle to `~/projects/dsh-superagent-prototype`, builds
it, creates the `superagent` DSH profile, and installs the launcher. First-time
setup needs a GitHub account for the agent, a `gh-agent` wrapper, and panel
settings. See [DSH superagent](docs/dsh-superagent.md).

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

`install.sh work` also installs several third-party plugins;
[Work Claude Code profile](docs/work-claude.md#install-on-the-work-machine) lists them
all. If the work machine does not allow them, use
`INSTALL_PLUGINS=0 ./install.sh work`.

## Daily use

```sh
opencode                   # personal coding
opencode-personal          # same thing, explicit name
fm-personal                # personal firstmate (OpenCode primary)
dsh-superagent start       # personal DSH superagent (panel on 127.0.0.1:3082)
dsh-superagent status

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
- `/update-skills` — update stow and simple-english, reinstall the pinned pstack and
  Trail of Bits skills, then run the doctor.

## Safety rules

- This repo contains configuration only. It must never contain credentials, tokens,
  `.env` files, session history, or firstmate state.
- `CLAUDE_CONFIG_DIR` isolates work Claude Code. The work profile is not linked into
  `~/.claude`.
- Firstmate homes live under `~/.local/share/firstmate/`, outside this repo.
- `install-work.sh` does not bypass corporate policy. If your organization manages
  Claude Code settings, managed settings still win.
- Review third-party skills and plugins before use. The Trail of Bits skills and
  pstack are each pinned to one commit in both profiles. For pstack, each harness uses
  its own copy from that commit, so their contents can differ. If a plugin step fails,
  an older Claude plugin can still be in use; the installer exits with an error. The
  `skills` CLI version and OpenCode's Superpowers (`v7.0.0`) are pinned too, but not
  everything the CLI downloads. Not pinned: stow and simple-english (OpenCode), the
  other Claude plugins (including Superpowers), and the firstmate checkout, which has
  its own updater.
- Context7 is a remote service. Prompts and library queries leave the machine
  when the agent uses it.
- nono is a sandbox. It lowers risk but does not prove that a command is safe.
- DSH superagent workers run with `danger-full-access` as your OS user and can
  read your home directory. Use a dedicated OS account if you need isolation.
- The superagent acts through its own GitHub account (`gh-agent`). Do not sign
  that wrapper in as yourself.

## Updating

On an older install, follow [Before you pull](docs/work-claude.md#before-you-pull)
before any Git command that changes files.

```sh
./install.sh personal      # re-link after changing profile files
./install.sh skills        # update stow and simple-english; reinstall pinned skills
./install.sh firstmate     # create/repair the home and launchers (does not pull)
./install.sh dsh --update  # pull and rebuild the superagent bundle
./install.sh tools         # reinstall pinned nono and upgrade Serena
git -C ~/projects/firstmate pull --ff-only
```

Use firstmate's `/updatefirstmate` from inside a firstmate session for its supported
update path.

## Documentation

- [Architecture and boundaries](docs/architecture.md)
- [Agent tools](docs/agent-tools.md)
- [Personal OpenCode profile](docs/personal-opencode.md)
- [Work Claude Code profile](docs/work-claude.md)
- [Firstmate](docs/firstmate.md)
- [DSH superagent](docs/dsh-superagent.md)
- [Skills and plugins](docs/skills.md)
- [Per-project skills](docs/per-project-skills.md)
