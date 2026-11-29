# Architecture and boundaries

The repo has one job: make the right harness use the right configuration without
letting work and personal context mix.

## Profiles and config roots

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
| `agents/` (files in `profiles/MANIFEST`) | `~/.config/opencode/agents/` |
| `commands/` (files in `profiles/MANIFEST`) | `~/.config/opencode/commands/` |
| `shared/skills/` | `~/.config/opencode/dev-setup-skills/` |

pstack lives outside the repo in `~/.agents/skills/`, which OpenCode discovers
globally. Superpowers is loaded as an OpenCode plugin from `opencode.jsonc`.

### Personal: DeepSeek Harness superagent

- Config root: `$DSH_HOME/profiles/superagent` (default `~/.dsh/profiles/superagent`)
- Harness: DeepSeek Harness
- Bundle: `dsh-superagent` from `~/projects/dsh-superagent-prototype`
- Launcher: `dsh-superagent` (start, stop, restart, status)
- State: `~/.dsh/state/superagent`
- Panel: `http://127.0.0.1:3082`

Files managed from `profiles/dsh-superagent/`:

| Repo path | Live path |
| --- | --- |
| `cordis.patch.yml` (template) | `~/.dsh/profiles/superagent/cordis.patch.yml` |

The machine config is rendered, not linked. `stateDir` must be an absolute path,
so the installer renders the template once and then leaves a configured file
alone. The bundle is installed as a `link:` dependency, so edits in the checkout
apply after a restart.

This profile is part of the personal context. It has its own state directory,
its own tmux session, and its own GitHub account. It does not use the OpenCode
config or the work Claude config.

### Work: Claude Code

- Config root: `~/.claude-work` via `CLAUDE_CONFIG_DIR`
- Harness: Claude Code
- Launcher: `claude-work`
- Firstmate home: `~/.local/share/firstmate/work`
- Firstmate launcher: `fm-work`

Files managed from `profiles/claude-work/`:

| Repo path | Live path |
| --- | --- |
| `CLAUDE.md` | `~/.claude-work/CLAUDE.md` |
| `settings.json` (merged, not linked) | `~/.claude-work/settings.json` |
| `agents/` (files in `profiles/MANIFEST`) | `~/.claude-work/agents/` |
| `commands/` (files in `profiles/MANIFEST`) | `~/.claude-work/commands/` |
| `skills/*/` (each skill, if any) | `~/.claude-work/skills/` |
| `shared/skills/stow/` | `~/.claude-work/skills/stow/` |
| `shared/skills/redshift-guide/` | `~/.claude-work/skills/redshift-guide/` |

Claude Code writes credentials, history, and session state into
`~/.claude-work/`. Those files stay there and are never linked into this repo.
The repo owns only the linked files and the required values in `settings.json`.
`agents/` and `commands/` are real directories, so new files there stay out of
this repo. Only files listed in `profiles/MANIFEST` are linked. If the installer finds
an old directory symlink, it uses `scripts/detach-profiles.sh` to make a checked copy
of everything in it first, so your own files stay in the live profile.
`scripts/check-profile-files.sh` fails if `profiles/` differs from the manifest. Do
not delete the files it reports until you have checked the live copies.

## Why symlinks instead of copies

Editing a linked file in this repo updates the live profile immediately. The
installers move existing files, and symlinks that point outside this repo, into a new
private directory under `~/.local/state/development-setup/backups/` before replacing
them. An identical file is replaced without a backup. `LINKS.txt` records where moved
links were. Old directory symlinks are copied, not moved; their backups list the
original paths in `SOURCES.txt`.
Symlinks that already point at the repo are left alone, so installs are idempotent.
There are two exceptions. The DSH machine config is rendered, because `stateDir`
must be an absolute path. The work `settings.json` is merged, because Claude Code
writes to it. The installer adds the required values, keeps other live settings,
saves a backup first, and makes the file readable only by you. It never removes a rule, so if you delete one from the
repo, delete it from the live file too. Re-run `./install.sh work` after editing
the repo's copy.

## Why `CLAUDE_CONFIG_DIR`

Claude Code stores sign-in state, settings, plugins, skills, and history under its
config directory. Pointing work sessions at `~/.claude-work` gives a complete
boundary without changing the default `claude` behavior on a personal machine.

The wrapper exports the variable:

```sh
export CLAUDE_CONFIG_DIR="${CLAUDE_WORK_CONFIG_DIR:-$HOME/.claude-work}"
exec claude "$@"
```

A session started through `claude-work` does not use the config, sign-in files, or
plugins in `~/.claude`. It still inherits environment variables, including any that
hold credentials. The wrapper, installers, and doctor ignore the caller's
`CLAUDE_CONFIG_DIR` for the work profile. For another location, see
[Custom directory](work-claude.md#custom-directory).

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

- Credentials, tokens, `.env` files, or Claude/OpenCode/DSH session history.
- Firstmate state, backlog, reports, or cloned projects.
- DSH state, the `superagent` profile database, or the bundle checkout.
- Machine-specific paths. Override them with environment variables instead:
  - `FIRSTMATE_ROOT`
  - `FIRSTMATE_PERSONAL_HOME`
  - `FIRSTMATE_WORK_HOME`
  - `CLAUDE_WORK_CONFIG_DIR`
  - `XDG_CONFIG_HOME`
  - `XDG_STATE_HOME`
  - `DSH_HOME`
  - `DSH_SUPERAGENT_ROOT`
  - `DSH_SUPERAGENT_PROFILE`
  - `DSH_SUPERAGENT_REPO`
  - `DSH_SUPERAGENT_URL`
