---
description: Verify the current branch and create local commits without pushing
---

Prepare this branch to ship, but do not push.

1. Inspect the diff and the repository's existing test, lint, and typecheck commands.
2. Run them. If something fails, fix the cause and rerun.
3. Review the final diff for debug leftovers, secrets, and unrelated changes.
4. Make small conventional commits with the repo's existing style.
5. Report exactly what you changed, what you ran, and what still needs a human decision.

Use `$ARGUMENTS` as extra scope or instructions when provided.
