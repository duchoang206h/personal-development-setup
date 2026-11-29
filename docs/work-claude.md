# Work Claude Code profile

## Why a separate config directory

`CLAUDE_CONFIG_DIR` points Claude Code at a different root for settings,
credentials, plugins, skills, and history. The work profile uses
`~/.claude-work`, so a work login never shares state with the default
`~/.claude` profile.

This is lighter than a separate OS user and works on a company laptop. If your
organization requires full OS-level separation, use a separate user account
instead and copy only `profiles/claude-work/` into that account.

## Before you pull

Older installs linked `settings.json`, `agents/`, and `commands/` from the live
profile into this repo. On such a machine, changes to the live profile are
uncommitted changes in the repo. Pulling, stashing, discarding, or switching branches
can then change or remove your live settings and files. Check first:

```sh
ls -ld ~/.claude-work/{settings.json,agents,commands} ~/.config/opencode/{agents,commands}
```

If any of these is a symlink (`->`), separate it from the repo before you update. Do
not stash, discard, or commit the changes, and never run `git clean`.

1. Close Claude Code, firstmate, and OpenCode. If you use a custom work directory,
   export `CLAUDE_WORK_CONFIG_DIR` first (see [Custom directory](#custom-directory)).
2. In the repo, fetch without pulling, then save the script outside the repo and
   read it:

   ```sh
   git fetch origin
   git show origin/main:scripts/detach-profiles.sh > ~/detach-profiles.sh
   less ~/detach-profiles.sh
   ```

3. Run `bash ~/detach-profiles.sh`. It saves and checks a copy of everything, then
   replaces each link with a private copy. It does not change the repo. Note the
   backup path it prints.
4. Run the `ls` command above again. Nothing should be a symlink. Check that your
   settings, agents, and commands are all in the live profile.
5. Only now tidy the repo. List every change, including ignored files:

   ```sh
   git status --short --ignored profiles/
   ```

   Move your own agents and commands out of `profiles/`. They are already in the
   live profile. If the changes to `settings.json` are only your live settings,
   restore the repo's copy:

   ```sh
   git restore profiles/claude-work/settings.json
   ```

   Review any other change before you touch it. Never commit personal settings: the
   installer makes every value in the repo's `settings.json` required.
6. Update and install. Run only the installers for profiles you use. If the pull
   cannot fast-forward, stop and fix that first.

   ```sh
   git pull --ff-only
   ./install.sh work
   ./install.sh personal
   ./doctor.sh
   ```

7. Compare the live profile with the backup before you restart your agents. Keep the
   backup until everything works.

Required values replace yours. For example, `cleanupPeriodDays` becomes 30, and
Claude Code deletes older session history. If you need more history, change the
value in the repo, review it, and commit it before you install.

The personal setup used to install pstack from another source. The installer does not
remove those skills, so check `~/.agents/skills/` for old ones.

## Custom directory

The launchers, installers, and doctor ignore `CLAUDE_CONFIG_DIR` for the work profile,
because it may point at another profile. The launchers, work installer, and doctor
warn when they ignore it. If you used it for a company directory, add this to your
shell profile instead:

```sh
export CLAUDE_WORK_CONFIG_DIR=/path/to/company/claude
```

Setting it only for the install is not enough: later sessions would use
`~/.claude-work`.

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
- links `CLAUDE.md` and each file in `agents/` and `commands/`
- merges the required settings into a private `settings.json` (needs `python3`)
- links each skill in `profiles/claude-work/skills/`
- links the vendored `stow` and `redshift-guide` skills
- installs the `claude-work` and `fm-work` launchers
- if `claude` is installed, adds the plugin marketplaces and installs:
  - `superpowers@claude-plugins-official`
  - `pyright-lsp@claude-plugins-official` (needs `pyright` on PATH)
  - `security-guidance@claude-plugins-official`
  - `astronomer-data@astronomer`
  - `pstack@cursor-plugins`, `property-based-testing@trailofbits`, and
    `differential-review@trailofbits`, pinned in `scripts/versions.sh` (needs
    Claude Code 2.1.324 or later)

The installer stops before changing anything if the live settings are invalid or the
repo's `settings.json` has uncommitted changes. If a plugin step fails, it installs
the profile files, lists the problems, and exits with an error. **An older or unpinned
plugin can still be in use until you fix them.** `./doctor.sh` checks the pinned
plugins' commits and says when it cannot check one.

The first `claude-work` run asks you to sign in with the work account. Verify the
active account with `/status`.

## Corporate policy

Managed settings always win over user settings. If your organization blocks
third-party marketplaces or plugins, run `INSTALL_PLUGINS=0 ./install.sh work`. It
installs no plugins, and the repo-managed commands, reviewer, settings, and skills
still work. It does not remove plugins that are already installed.

Do not copy work credentials, session history, or repository data into this
repo. The installer links configuration files and merges `settings.json`.

## What is configured

### `settings.json`

- Denies reads of `.env`, `.env.*`, and `secrets/**` in Claude's current directory
  and below. This also blocks `.env.example`. These rules do not cover parent
  directories or other projects. They are not a sandbox: a shell command or script
  may still read those files. Use a sandbox such as nono for stronger isolation.
- Asks before `git push`, creating or merging a PR with `gh`, `aws` commands, and
  common Terraform, kubectl, and Helm changes. An unattended `fm-work` worker stops and
  waits at these prompts. Other ways to run these actions may not match.
- Pins the `cursor-plugins` (pstack) and `trailofbits` marketplaces.
- Disables AI co-author trailers.
- Keeps local session history for 30 days. Claude Code deletes older history.

No model is pinned; use the work organization's approved model.

### `CLAUDE.md`

Work-only boundaries, data-handling rules, pstack/Superpowers usage, verification
requirements, and a rule to ask before push/PR/deploy actions.

### Agents and commands

- `reviewer` — read-only review subagent.
- `/plan`, `/review`, `/ship`, `/handoff` — the same workflow commands as the
  personal profile, tailored for work approvals.

### MCP servers

`./install.sh tools` adds Serena and Context7 to the work profile if it is installed.
Context7 is a remote service, so never put company code, data, or internal names in
its queries. See [agent-tools.md](agent-tools.md).

### Plugins

- Superpowers (official marketplace).
- pyright-lsp and security-guidance (official marketplace).
- property-based-testing and differential-review (Trail of Bits, pinned).
- astronomer-data (Astronomer marketplace): Airflow DAG authoring, testing,
  debugging, 2-to-3 migration, and lineage.
- pstack (Cursor plugin marketplace; its Claude Code adapter).

See [skills.md](skills.md#backend-stack) for what each one does and its side
effects.

## Update

If this machine uses the old links, follow [Before you pull](#before-you-pull) first.

```sh
./install.sh work                 # re-link, merge settings, update pinned plugins
./install.sh skills --target work # refresh local stow link
```

To update a pinned plugin, review the upstream changes, then set the same commit in
`scripts/versions.sh` and `profiles/claude-work/settings.json`. Other plugin
updates are managed by Claude Code's marketplace mechanism. Use
`claude-work` then `/plugin` or `claude plugin update`.

## Verify

```sh
./doctor.sh
claude-work
```

Inside Claude Code, run `/status` to confirm the config directory and account, and
`/plugin` to see installed plugins.
