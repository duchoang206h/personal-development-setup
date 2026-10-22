# Personal OpenCode profile

## Install

```sh
./install.sh personal
./install.sh skills
```

`install.sh personal` links the config, global instructions, agents, commands,
and the vendored `stow` skill into `~/.config/opencode`. It also installs the
`opencode-personal` launcher.

`install.sh skills` installs:

- pstack, all skills, globally for OpenCode via the `skills` CLI.
- firstmate's standalone `stow` skill globally for OpenCode.
- The Simple English writing skill globally for OpenCode.

pstack lands in `~/.agents/skills`, which OpenCode discovers automatically.
The repo also links `shared/skills` to `~/.config/opencode/dev-setup-skills` and
declares that path in `opencode.jsonc`, so `stow` is available even if the global
install is removed.

## What is configured

### `opencode.jsonc`

- Superpowers pinned to `v7.0.0` as an OpenCode plugin.
- Local skills path for repo-managed skills.
- Conservative permission rules:
  - ask before reading `.env` files
  - deny `sudo`
  - deny force-push
  - deny catastrophic `rm -rf /` and `rm -rf ~`
- Update checks notify instead of auto-installing.

No default model is set. Pick one with `/model` so the config stays portable
across providers and subscriptions.

### `AGENTS.md`

Global personal instructions: pstack for non-trivial work, Superpowers for
planning/TDD, real verification, small changes, and no secrets in git.

### Agents

- `reviewer` — read-only review subagent. It cannot edit files or spawn more
  subagents.

### Commands

| Command | Purpose |
| --- | --- |
| `/plan <task>` | Read-only planning pass using the built-in `plan` agent |
| `/review` | Review the current diff with the `reviewer` subagent |
| `/ship` | Run verification, fix failures, create local commits, no push |
| `/handoff` | Write a compact next-session handoff |
| `/poteto <task>` | Load pstack's `poteto-mode` skill explicitly |
| `/update-skills` | Update pstack, stow, and simple-english, then run the doctor |

## Verify

```sh
./doctor.sh
opencode
```

Inside OpenCode, ask it to list skills. You should see pstack skills, Superpowers
skills after the plugin installs, `stow`, and `simple-english`.

## Update

```sh
./install.sh skills
```

Superpowers is pinned. To move to a newer release, edit the `plugins` entry in
`profiles/opencode-personal/opencode.jsonc`, then restart OpenCode.

## Remove

Stop OpenCode, then remove the symlinks in `~/.config/opencode` and the
`opencode-personal` launcher. Backups from installation are under
`~/.local/state/development-setup/backups/`. pstack is global; remove it with
`npx skills remove -g`. Superpowers is installed by OpenCode's plugin manager;
remove the entry from `opencode.jsonc` and restart.
