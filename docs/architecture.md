# Architecture and boundaries

The repo has one job: make the right harness use the right configuration without
letting work and personal context mix.

## Two profiles, two config roots

### Personal: OpenCode

- Config root: `~/.config/opencode`
- Harness: OpenCode V2
- Launcher: `opencode` (default) or `opencode-personal`
- Firstmate home: `~/.local/share/firstmate/personal`
- Firstmate launcher: `fm-personal`

Files linked from `profiles/opencode-personal/`:

| Repo path | Live path |
| --- | --- |
| `opencode.jsonc` | `~/.config/opencode/opencode.jsonc` |
| `AGENTS.md` | `~/.config/opencode/AGENTS.md` |
| `agents/` | `~/.config/opencode/agents/` |
| `commands/` | `~/.config/opencode/commands/` |
| `shared/skills/` | `~/.config/opencode/dev-setup-skills/` |

pstack lives outside the repo in `~/.agents/skills/`, which OpenCode discovers
globally. Superpowers is loaded as an OpenCode plugin from `opencode.jsonc`.

### Work: Claude Code

- Config root: `~/.claude-work` via `CLAUDE_CONFIG_DIR`
- Harness: Claude Code
- Launcher: `claude-work`
- Firstmate home: `~/.local/share/firstmate/work`
- Firstmate launcher: `fm-work`

Files linked from `profiles/claude-work/`:

| Repo path | Live path |
| --- | --- |
| `CLAUDE.md` | `~/.claude-work/CLAUDE.md` |
| `settings.json` | `~/.claude-work/settings.json` |
| `agents/` | `~/.claude-work/agents/` |
| `commands/` | `~/.claude-work/commands/` |
| `shared/skills/stow/` | `~/.claude-work/skills/stow/` |

Claude Code writes credentials, history, and session state into
`~/.claude-work/`. Those files stay there and are never linked into this repo.
The repo only owns the linked configuration files.

## Why symlinks instead of copies

Editing a file in this repo updates the live profile immediately. The installers
move pre-existing regular files into
`~/.local/state/development-setup/backups/<timestamp>/` before replacing them.
Symlinks that already point at the repo are left alone, so installs are idempotent.

## Why `CLAUDE_CONFIG_DIR`

Claude Code stores sign-in state, settings, plugins, skills, and history under its
config directory. Pointing work sessions at `~/.claude-work` gives a complete
boundary without changing the default `claude` behavior on a personal machine.

The wrapper exports the variable:

```sh
export CLAUDE_CONFIG_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude-work}"
exec claude "$@"
```

A work session started through `claude-work` cannot pick up personal
`~/.claude` credentials or plugins. If `CLAUDE_CONFIG_DIR` is already set to a
company-managed location, the wrapper preserves it.

## Firstmate homes

Firstmate stores projects, backlog, task state, scout reports, and captain
preferences under `FM_HOME`. Work and personal get separate homes:

```text
~/.local/share/firstmate/
├── personal/        # fm-personal, OpenCode primary
│   ├── config/
│   ├── data/
│   ├── projects/
│   └── state/
└── work/            # fm-work, Claude primary
    ├── config/
    ├── data/
    ├── projects/
    └── state/
```

The firstmate checkout itself is shared code at `~/projects/firstmate`. Each
launcher sets `FM_HOME` and then starts the harness from that checkout. This keeps
one updatable copy of firstmate while isolating private state.

Both homes use the tmux runtime backend by default. Workers get disposable git
worktrees through treehouse, so parallel tasks do not collide.

## What is deliberately not in this repo

- Credentials, tokens, `.env` files, or Claude/OpenCode session history.
- Firstmate state, backlog, reports, or cloned projects.
- Machine-specific paths. Override them with environment variables instead:
  - `FIRSTMATE_ROOT`
  - `FIRSTMATE_PERSONAL_HOME`
  - `FIRSTMATE_WORK_HOME`
  - `CLAUDE_CONFIG_DIR`
  - `XDG_CONFIG_HOME`
  - `XDG_STATE_HOME`
