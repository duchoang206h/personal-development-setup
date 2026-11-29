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

- Size the task first (see Task sizing). For L tasks, use
  `/pstack:poteto-mode <task>` after the design step.
- Follow the repository's existing conventions over generic preferences.
- Reproduce bugs before fixing them; write a failing test when the repo supports it.
- Verify with the real build, test, lint, and typecheck commands. Do not report
  success from a compile or a self-report.
- Keep changes small, reviewable, and scoped to the request.

## Task sizing

Pick a tier before starting. The tier decides which process to use.

- **S, small** (about 20 lines or less in one file; an obvious fix, config, or copy
  change): do it directly and run the relevant test. No plan or subagents.
- **M, medium** (one feature, a few files, clear logic): write a short plan in chat,
  then build. Write logic tests first, and verify before finishing.
- **L, large or risky** (several modules, unclear design, or any area listed
  below): use Superpowers brainstorming for the design, then pstack `poteto-mode`
  to build, test, and review it. Use property-based tests for number logic.

When unsure, pick the higher tier. Auth, payments, data migrations, and financial
calculations are always L, even for a one-line change. State the tier first.
"full" means L. "quick" means S, but never for those areas.
Keep reviews inside company-approved tools. Never send a diff to another vendor's
model without explicit company approval.

## Skills

- Stack-specific skills live in the project, not in the global profile. If a project
  uses AWS, GitHub Actions, MongoDB, Redis, Stripe, or Postgres and has no matching
  skill, say so instead of guessing.
- Use `property-based-testing` for money and number logic. Ask before adding a
  test library.
- Use `differential-review` only for L tasks. Write its report inside the current
  project, never to the Desktop, a temp folder, or `~/.claude`, and do not commit it
  unless asked. Read old versions with `git show` or `git diff`. Do not check out
  another commit in the working tree.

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
