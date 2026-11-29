# Personal engineering instructions

You are running in the personal OpenCode profile. Do not assume work context,
work credentials, or employer policies.

## How to work

- Size the task first (see Task sizing). For L tasks, use pstack's `poteto-mode`
  skill after the design step.
- Prefer the smallest change that solves the actual problem. Delete more than you add.
- Reproduce bugs before fixing them. Write the failing test first when a cheap test path exists.
- Verify with the real command or artifact. Never report success from a compile,
  a guess, or an agent's self-report.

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

## Git and safety

- Work on a branch; keep commits small and reviewable.
- Never force-push a shared branch. Never rewrite published history without asking.
- Never commit secrets, tokens, `.env` files, session history, or firstmate state.
- Ask before irreversible or externally visible actions. Otherwise proceed and report.

## Tooling

- `pstack`: rigorous workflows. Run `/poteto-mode <task>` or load the `poteto-mode` skill.
- `superpowers`: brainstorming, planning, TDD, debugging, and review skills.
- `stow`: save durable session knowledge with `/stow`.
- `simple-english`: write docs and replies in plain English. Use it for
  runbooks, READMEs, and explanations for readers outside the field.
- `fm-personal`: firstmate for parallel work across isolated git worktrees.
  Use it when a task naturally splits into independent pieces, not for a single small change.

## Style

- Lead with the outcome, then the evidence.
- Keep explanations short and concrete.
- Cite files and commands with exact paths.
