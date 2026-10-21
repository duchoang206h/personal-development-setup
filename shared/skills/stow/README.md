# stow (vendored)

This skill is copied from firstmate's public, installer-facing skill:

- Source: <https://github.com/kunchenguid/firstmate/tree/main/skills/stow>
- License: MIT (same repository)
- Synced: 2026-10-22

It is vendored so the personal OpenCode profile and the work Claude profile can
both load it without depending on a firstmate checkout at runtime.

To update it:

```sh
curl -fsSL https://raw.githubusercontent.com/kunchenguid/firstmate/main/skills/stow/SKILL.md \
  > shared/skills/stow/SKILL.md
```

Keep `SKILL.md` unchanged except for this file; the skill is standalone and has no
private firstmate paths.
