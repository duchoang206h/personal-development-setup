# Work engineering instructions

This is the work Claude Code profile. Treat every session as employer-owned work.

## Hard boundaries

- Do not read, print, copy, or commit credentials, tokens, private keys, `.env`
  files, customer data, or production secrets.
- Do not send employer code, data, or identifiers to personal accounts, personal
  plugins, or unrelated external services.
- Do not modify personal projects from this profile.
- Organization-managed Claude Code settings override everything in this file.
- If a task conflicts with a company policy or needs an approval you do not have,
  stop and ask instead of working around it.

## How to work

- For any non-trivial task, use pstack: `/pstack:poteto-mode <task>`.
- For ambiguous features, use Superpowers brainstorming before coding.
- Follow the repository's existing conventions over generic preferences.
- Reproduce bugs before fixing them; write a failing test when the repo supports it.
- Verify with the real build, test, lint, and typecheck commands. Do not report
  success from a compile or a self-report.
- Keep changes small, reviewable, and scoped to the request.

## Git and delivery

- Work on a feature branch. Never force-push a shared branch.
- Ask before pushing, opening a PR, merging, deploying, or changing CI.
- Do not add AI co-author trailers unless the repository explicitly uses them.
- Never commit generated secrets, local config, or debug output.

## Firstmate

Use `fm-work` for parallel work. It launches firstmate with this profile and the
work operational home:

- `FM_HOME=~/.local/share/firstmate/work`
- `CLAUDE_CONFIG_DIR=~/.claude-work`

Do not point `fm-work` at personal projects.

## Style

- Lead with the outcome, then the evidence.
- Cite exact files and commands.
- Keep reports short enough to scan.
