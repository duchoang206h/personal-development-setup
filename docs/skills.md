# Skills and plugins

The setup installs four things, each for a different job.

## Update everything

Run this command from any OpenCode session:

```text
/update-skills
```

The command runs `./install.sh skills` and then `./doctor.sh`. It updates pstack,
stow, and simple-english. It does not update Superpowers, which is pinned, or
firstmate, which has its own update command.

## pstack

Rigorous engineering workflows by Lauren Tan, mirrored for Claude Code, Codex,
OpenCode, and other harnesses.

- Source: <https://github.com/backnotprop/pstack>
- Install: `./install.sh skills` (all skills, OpenCode)
- Location: `~/.agents/skills/`
- Entry point: `poteto-mode`
- Usage:
  - OpenCode: `/poteto <task>` or load the `poteto-mode` skill.
  - Claude Code: `/pstack:poteto-mode <task>` after the plugin installs.

pstack covers investigation, bug fixes, performance, features, refactoring,
prototypes, verification, review, shipping, and autonomous runs. It also carries
the principles and playbooks that `poteto-mode` routes to.

`poteto-mode` depends on most of the other pstack skills, so the installer takes
all of them rather than a hand-picked subset.

Update:

```sh
./install.sh skills
# or
npx -y skills@latest update --global --yes
```

## Superpowers

A complete development methodology: brainstorming, design, planning, git
worktrees, subagent-driven development, TDD, debugging, and code review.

- Source: <https://github.com/obra/superpowers>
- OpenCode: plugin in `opencode.jsonc`, pinned to `v7.0.0`
- Claude Code: `superpowers@claude-plugins-official`
- Usage: skills trigger automatically; ask for "superpowers" or load
  `brainstorming` / `writing-plans` explicitly.

Update: change the pin in `profiles/opencode-personal/opencode.jsonc` and restart
OpenCode. For Claude Code, use `/plugin` or `claude plugin update`.

## stow

A standalone skill that sweeps the current conversation for durable knowledge and
files it through explicit instructions, project conventions, or a private
`.stow-notes.md` fallback. It curates tiered, decaying notes instead of appending
forever.

- Source: <https://github.com/kunchenguid/firstmate/tree/main/skills/stow>
- Vendored at `shared/skills/stow/`
- OpenCode: linked via `~/.config/opencode/dev-setup-skills`
- Claude work: linked into `~/.claude-work/skills/stow`
- Usage: `/stow`, or ask to save what was learned before a context reset.

Update by replacing `shared/skills/stow/SKILL.md` from upstream.

## Simple English

A writing skill that turns technical text into plain English in the spirit of
ASD-STE100 Simplified Technical English. It removes jargon, hedging, em-dashes,
and decorative formatting. Use it for docs, READMEs, runbooks, error messages,
and release notes.

- Source: <https://github.com/AminBlg/SimpleEnglish>
- Install: `./install.sh skills`
- Location: `~/.agents/skills/simple-english/`
- Usage: ask for "simple English", "plain English", "no jargon", or "STE".

The installer copies the skill only. The upstream session hook and Claude output
style are not installed. OpenCode loads the skill when the request matches.

Update:

```sh
./install.sh skills
# or
npx -y skills@latest update --global --yes
```

## Adding another skill pack

For OpenCode, the `skills` CLI is the simplest path:

```sh
npx -y skills@latest add <owner>/<repo> --global --agent opencode
```

OpenCode discovers `~/.agents/skills` automatically. If you want the pack
reproducible in this repo, add the install command to
`scripts/install-skills.sh` and record the source here.

For Claude work, prefer a marketplace plugin:

```sh
claude-work
/plugin marketplace add <owner>/<repo>
/plugin install <plugin>@<marketplace>
```

Or place a standalone skill in `profiles/claude-work/skills/<name>/SKILL.md` and
re-run `./install.sh work`.

## Trust

Skills and plugins run with your agent's permissions. Review a pack before
installing it, especially at work. The installers do not fetch arbitrary content
from this repo; they only run the explicit commands shown above.
