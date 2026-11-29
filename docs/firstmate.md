# Firstmate

Firstmate is an "agent distro": a checkout of instructions, skills, and scripts
that turns a normal terminal agent into a coordinator. You talk to one first mate;
it spawns autonomous crewmates in isolated git worktrees and reports finished PRs,
local merges, or investigation reports.

It is not a model or a standalone CLI. The checkout is the product.

## What this repo installs

- Shared firstmate code: `~/projects/firstmate`, cloned from the private
  [`duchoang206h/firstmate`](https://github.com/duchoang206h/firstmate) fork.
  The fork carries the Slack Relay connector that upstream does not have.
- Personal operational home: `~/.local/share/firstmate/personal`
- Work operational home: `~/.local/share/firstmate/work`
- Launchers:
  - `fm-personal` — OpenCode primary, personal home
  - `fm-work` — Claude Code primary, work home

Each home has its own `config/`, `data/`, `projects/`, and `state/`. The checkout
is shared so updates happen once.

## Install

```sh
./install.sh firstmate          # personal
./install.sh firstmate --work   # work, requires Claude Code
```

The script clones the checkout if needed, creates the home directories, sets the
runtime backend to `tmux`, sets the crew harness (`opencode` for personal,
`claude` for work), seeds `data/captain.md`, and installs the launcher.

The clone URL defaults to `https://github.com/duchoang206h/firstmate.git`.
Set `FIRSTMATE_REPO_URL` to use a different URL. An existing checkout is reused
as-is; if its `origin` points somewhere else, the installer warns and prints the
`git remote set-url` command to repoint it.

It does not pull updates automatically and does not overwrite a backend or
harness choice you changed later.

## Launch

Firstmate is easiest to watch inside tmux:

```sh
tmux new -s firstmate
fm-personal
```

Crew tasks appear as `fm-<id>` windows. If you launch outside tmux, firstmate
creates or reuses a detached `firstmate` session; attach with:

```sh
tmux attach -t firstmate
```

## First launch

Firstmate's bootstrap checks its toolchain and reports anything missing with an
install command. It may ask before installing. Universal requirements include:

- `node`, `git`
- `gh`, authenticated with `gh auth login`
- `no-mistakes`
- `gh-axi`, `chrome-devtools-axi`
- `tasks-axi`, `quota-axi`
- `treehouse` for the tmux backend

Optional: `jq` for dispatch profiles and non-tmux backends; `lavish-axi` for
visual reports.

## Usage

Talk to it like a technical lead:

```text
Look at my project xyz. Fix the flaky login test and add dark mode.
```

```text
Investigate why the tray app leaks memory while idle. Write a report; do not change code.
```

```text
Ship the two independent fixes in parallel and give me the PRs.
```

Useful built-ins:

| Command | Purpose |
| --- | --- |
| `/bearings` | Fleet digest: what is running, waiting, or blocked |
| `/ahoy` | Recap since your last message and walk open decisions |
| `/afk` | Away-mode supervision |
| `/quiet` | Keep routine wakes quiet while you stay in the session |
| `/updatefirstmate` | Guarded firstmate update |
| `/stow` | Save durable session knowledge |

## How the boundary works

- `fm-personal` uses `FM_HOME=~/.local/share/firstmate/personal`, OpenCode, and
  the personal config.
- `fm-work` uses `FM_HOME=~/.local/share/firstmate/work`, Claude Code, and
  `CLAUDE_CONFIG_DIR=~/.claude-work`.
- Each home clones projects under its own `projects/` directory.
- Work and personal backlogs, reports, and task state never share a home.

Within a home, workers run in disposable worktrees. The first mate is read-only
over your project clones except for guarded, captain-approved operations. Workers
make the actual changes and deliver through the configured merge authority.

## Update

Use the in-session command:

```text
/updatefirstmate
```

For a manual checkout update:

```sh
git -C ~/projects/firstmate pull --ff-only
```

Re-run `./install.sh firstmate` only to repair links, homes, or launchers.

## Remove

Stop any firstmate sessions and tmux windows, then remove the two launchers and
the homes. The shared checkout can be deleted separately. Do not delete a home
while tasks are in flight.
