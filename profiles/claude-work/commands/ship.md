---
description: Verify the current branch and create local commits without pushing
---

Prepare this branch to ship, but do not push, open a PR, or deploy.

1. Inspect the diff and find the repository's test, lint, typecheck, and build commands.
2. Run them. If something fails, fix the cause and rerun.
3. Review the final diff for secrets, debug leftovers, and unrelated changes.
4. Make small commits using the repository's existing message style.
5. Report exactly what changed, what you ran, and what still needs approval.

Use `$ARGUMENTS` as extra scope or instructions when provided.
