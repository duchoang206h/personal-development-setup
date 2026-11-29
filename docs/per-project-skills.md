# Per-project skills

Install stack-specific skills only in projects that use that stack. This repo does
not install them.

## Rules

- Prefer the vendor's own skills. Install one skill at a time, pinned to a full
  commit. Do not install a whole collection, an MCP server, or a plugin that bundles
  one.
- Read every file at that commit first. A skill can tell the agent to run commands
  with your permissions.
- Get company approval before adding a third-party skill to a work project. Do not
  use one that sends code or data outside without approval.
- Run the command from the project root. Never add `--global`. Review the new files
  before committing them.

## Commands that were tested

Only each skill's `SKILL.md` was fully reviewed at these commits. Read the files in
`references/` before you install.

`aws-sdk-python-usage`, for projects that use boto3:

```sh
npx -y skills@1.9.1 add https://github.com/aws/agent-toolkit-for-aws/tree/fbcd1568f555ec13c7799dccc34e3b99f6b3c915/plugins/aws-core/skills/aws-sdk-python-usage \
  --agent claude-code --agent opencode
```

Its debug logging examples can write full requests and responses. Do not use them
with real data or secrets.

`gha-security-review`, for projects that use GitHub Actions:

```sh
npx -y skills@1.9.1 add getsentry/skills@a582c51ee29d0f35e6ac321340796f77d43da733 \
  --skill gha-security-review --agent claude-code --agent opencode
```

It covers attackers without write access and accepts version tags on first-party
actions. Also run `actionlint` and `zizmor` in CI, and pin actions to full commits.

## Other stacks

These skills have not been reviewed. Choose and review a commit, then run:

```sh
npx -y skills@1.9.1 add <owner>/<repo>@<full-commit> --skill <name> \
  --agent claude-code --agent opencode
```

| Stack | Source | Skills | Avoid |
| --- | --- | --- | --- |
| FastAPI | The FastAPI repo (`fastapi/.agents/skills/fastapi`) | `fastapi` | Check that your installed version includes it and your agent finds it |
| MongoDB | `mongodb/agent-skills` | `mongodb-schema-design`, `mongodb-query-optimizer`; `mongodb-connection` if needed | The plugin, `mongodb-mcp-setup` |
| Redis | `redis/agent-skills` | `redis-core` | `redis-docs-mcp`; Iris and agent-memory skills unless used |
| Postgres | `supabase/agent-skills` | `supabase-postgres-best-practices` | |
| Stripe | `stripe/ai` | `stripe-best-practices` | `stripe agent setup` (installs an MCP server) |

Add Sentry or Terraform skills only when a project uses them. For Airflow, start with
`astronomer-data`. The AWS MWAA skill also covers deployment and recommends AWS MCP.

## AWS access

Skills do not grant AWS access, but an agent can use any credentials available to it.

- Use temporary credentials for a least-privilege role, read-only where possible.
  Limit the role to the resources the task needs, because read-only access can still
  expose data and secrets. Do not give agents write access to production.
- The work profile asks before commands that start with `aws`. Scripts, boto3, and
  other command forms can bypass this, so IAM is the real limit.
- Deploy from CI with an approval step and OIDC instead of long-lived keys.
- Do not install the AWS plugins: `aws-core` and `aws-data-analytics` include MCP
  configuration, and so does `deploy-on-aws`. Sign in to AWS yourself instead of
  using `signing-in-to-aws`.

## GitHub access

- Use `gh`. Do not add the `github` plugin, a remote MCP server that uses a token.
- Do not add Trail of Bits' `gh-cli` plugin, whose hooks intercept commands, or
  `github-triage`, which can merge pull requests.
- Limit tokens to the repositories they need. Protect `main`, and require pull
  requests and passing CI where your plan supports it.
- Default workflows to `contents: read`. Never run untrusted pull request code where
  it can reach secrets or on a personal machine.
- The work profile asks before `git push`, `gh pr create`, and `gh pr merge`. Other
  forms, such as `gh api`, are not covered, so token scope is the real limit.
