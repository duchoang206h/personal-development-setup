# Work Claude Code profile

## Why a separate config directory

`CLAUDE_CONFIG_DIR` points Claude Code at a different root for settings,
credentials, plugins, skills, and history. The work profile uses
`~/.claude-work`, so a work login never shares state with the default
`~/.claude` profile.

This is lighter than a separate OS user and works on a company laptop. If your
organization requires full OS-level separation, use a separate user account
instead and copy only `profiles/claude-work/` into that account.

## Install on the work machine

```sh
git clone <this-repo> ~/projects/development-setup
cd ~/projects/development-setup

./install.sh work
./install.sh skills --target work
./install.sh firstmate --work
claude-work
```

`install.sh work`:

- creates `~/.claude-work`
- links `CLAUDE.md`, `settings.json`, `agents/`, `commands/`
- links the vendored `stow` and `redshift-guide` skills
- installs the `claude-work` and `fm-work` launchers
- if `claude` is installed, adds the official marketplace and installs:
  - `superpowers@claude-plugins-official`
  - `pyright-lsp@claude-plugins-official` (needs `pyright` on PATH)
  - `security-guidance@claude-plugins-official`
  - `pr-review-toolkit@claude-plugins-official`
  - `astronomer-data@astronomer`
  - `pstack@cursor-plugins`

The first `claude-work` run asks you to sign in with the work account. Verify the
active account with `/status`.

## Corporate policy

Managed settings always win over user settings. If your organization blocks
third-party marketplaces or plugins, `install.sh work` prints warnings and leaves
the local profile intact. Remove the plugin block from the script if needed; the
repo-managed commands, reviewer, settings, and `stow` skill still work.

Do not copy work credentials, session history, or repository data into this
repo. The installer only links configuration files.

## What is configured

### `settings.json`

- Denies reads of common secret files (`.env`, `.env.local`, `.env.production`,
  `secrets/**`).
- Disables AI co-author trailers.
- Keeps local session history for 30 days.

No model is pinned; use the work organization's approved model.

### `CLAUDE.md`

Work-only boundaries, data-handling rules, pstack/Superpowers usage, verification
requirements, and a rule to ask before push/PR/deploy actions.

### Agents and commands

- `reviewer` — read-only review subagent.
- `/plan`, `/review`, `/ship`, `/handoff` — the same workflow commands as the
  personal profile, tailored for work approvals.

### Plugins

- Superpowers (official marketplace).
- pyright-lsp, security-guidance, pr-review-toolkit (official marketplace).
- astronomer-data (Astronomer marketplace): Airflow DAG authoring, testing,
  debugging, 2-to-3 migration, and lineage.
- pstack (Cursor plugin marketplace; its Claude Code adapter).

See [skills.md](skills.md#backend-stack) for what each one does and its side
effects.

## Update

```sh
./install.sh work                 # re-link + refresh plugins
./install.sh skills --target work # refresh local stow link
```

Plugin updates are managed by Claude Code's marketplace mechanism. Use
`claude-work` then `/plugin` or `claude plugin update`.

## Verify

```sh
./doctor.sh
claude-work
```

Inside Claude Code, run `/status` to confirm the config directory and account, and
`/plugin` to see installed plugins.
