# Skills and plugins

This page lists the skills and plugins that the setup installs, what each one is for,
and which are pinned.

## Update everything

Run this command from any OpenCode session:

```text
/update-skills
```

The command runs `./install.sh skills` and then `./doctor.sh`. It updates stow and
simple-english, and reinstalls pstack and the two Trail of Bits skills at their pinned
commits. If one step fails, the command stops, and older skills can remain. It does not update
Superpowers, which is pinned, or firstmate, which has its own update command.

## pstack

Rigorous engineering workflows by Lauren Tan.

- Source: <https://github.com/cursor/plugins>, pinned by `PSTACK_REF` in
  `scripts/versions.sh`. OpenCode uses `pstack/`; Claude Code uses
  `harness/pstack/claude-code/` from the same commit.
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
# Review upstream, then set the same commit in scripts/versions.sh and
# profiles/claude-work/settings.json. Then run:
./install.sh skills      # OpenCode
./install.sh work        # Claude work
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
```

## Backend stack

Skills and plugins for Python, Redshift, and Airflow work, plus testing and security
review. `./install.sh work` installs them into the work profile. There is no
PostgreSQL skill yet.

### redshift-guide

Official AWS skill. Stops Claude from writing PostgreSQL habits into Redshift SQL
(`CREATE INDEX`, `string_agg`, `pg_catalog`, `text`, `SERIAL`). Covers DDL,
COPY/UNLOAD, system views, query performance, and storage. It is text only, with
no scripts, and it blocks or confirms destructive SQL.

- Source: <https://github.com/aws/agent-toolkit-for-aws/tree/c542bfe/plugins/aws-data-analytics/skills/redshift-guide>
- Vendored at `shared/skills/redshift-guide/` (commit `c542bfe`)
- Claude work: linked into `~/.claude-work/skills/redshift-guide`
- OpenCode: reachable via `~/.config/opencode/dev-setup-skills`

The full `aws-data-analytics` plugin also contains this skill, but it adds three
AWS MCP servers that use your AWS credentials. Only the skill is vendored.

Update by replacing the folder from upstream and recording the new commit here.

### astronomer-data

Astronomer's Airflow plugin: `authoring-dags`, `testing-dags`, `debugging-dags`,
`migrating-airflow-2-to-3`, `tracing-upstream-lineage`,
`tracing-downstream-lineage`, and more.

- Source: <https://github.com/astronomer/agents>
- Claude Code: `astronomer-data@astronomer`

Side effects:

- On session start it runs `af --version` in the background (a no-op without `af`).
- On every turn end it runs `uv run .../analyzing-data/scripts/cli.py stop`, so it
  expects `uv` on PATH.
- `analyzing-data` reads warehouse logins from `~/.astro/agents/`. Use a read-only
  database user or IAM role there. Never give it a production writer.

Redshift connects through the `redshift_connector` dialect; PostgreSQL is built in.

### pyright-lsp

Pyright language server: type errors, go-to-definition, and references for `.py`
files. Needs `pyright-langserver` on PATH (`npm i -g pyright` or
`pip install pyright`).

### security-guidance

Anthropic's security review plugin. Warns on risky patterns after edits, runs an
LLM review of the diff at the end of each turn, and reviews commits and pushes in
the background.

Side effects: on session start, if the Claude Agent SDK is missing, it creates a
venv and pip-installs it under `$CLAUDE_CONFIG_DIR/security/` (`~/.claude-work/security/`
for the work profile by default). The
end-of-turn review costs extra tokens.

### property-based-testing and differential-review

Two Trail of Bits skills, pinned by `TRAILOFBITS_REF` in `scripts/versions.sh`.
`./install.sh work` installs them as Claude plugins, and `./install.sh skills`
installs them for OpenCode. All instruction files were reviewed at that commit.
License: CC-BY-SA-4.0, so check its terms before copying or editing their files.

- `property-based-testing`: tests rules over many inputs. Use it for money and
  number logic.
- `differential-review`: security review of a diff, for L tasks only. It can write
  reports to the Desktop or `~/.claude` and may check out an old commit, so
  `CLAUDE.md` and `AGENTS.md` tell the agent not to. Those rules are not a sandbox.

Not installed: `mutation-testing` (does not cover Python), `modern-python` (its hook
changes how `python` and `pip` run), `supply-chain-risk-auditor` (sends package
names to outside services), `second-opinion` (can send code to another vendor; never
use it at work), and `insecure-defaults` (has no `SKILL.md`).

For stack-specific skills, see [per-project-skills.md](per-project-skills.md).

### Considered and skipped

- `redshift-api` (anthropics/claude-tag-plugins): built for Claude Tag, which signs
  its requests. In Claude Code they do not authenticate, and its script runs any
  SQL, including writes.
- `pr-review-toolkit`: overlaps with pstack and Superpowers. The installer does not
  remove an existing copy.
- `databases-on-aws`: covers Aurora DSQL only.
- Generic "senior-backend" community skills: overlap with Superpowers and are
  unreviewed.

PostgreSQL conventions (naming, migrations, indexing, lock-safe changes) will be a
custom skill, not a community one.

## Adding another skill pack

For OpenCode, the `skills` CLI is the simplest path:

```sh
npx -y skills@1.9.1 add <owner>/<repo>@<commit> --global --agent opencode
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
