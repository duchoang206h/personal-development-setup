---
description: Update global OpenCode skill packs and verify the setup
---

Update the global OpenCode skill packs. Some are pinned to reviewed versions.

1. Change to `~/projects/development-setup`.
2. Run `./install.sh skills`. This reinstalls pstack, `property-based-testing`, and
   `differential-review` at the commits pinned in `scripts/versions.sh`, and stow
   and simple-english at their latest revision. Do not change a pin unless the owner
   asks.
3. Run `./doctor.sh`.
4. Report which skill packs changed, the doctor summary, and any warning that
   still needs action.

Do not update the Superpowers plugin. It is pinned in
`profiles/opencode-personal/opencode.jsonc`. Do not update firstmate here. Use
firstmate's `/updatefirstmate` command from inside a firstmate session.

Use `$ARGUMENTS` as an optional skill name or extra instruction.
