---
description: Update global OpenCode skill packs and verify the setup
---

Update the global OpenCode skill packs from their upstream sources.

1. Change to `~/projects/development-setup`.
2. Run `./install.sh skills`. This reinstalls or updates pstack, stow, and
   simple-english at the latest upstream revision.
3. Run `./doctor.sh`.
4. Report which skill packs changed, the doctor summary, and any warning that
   still needs action.

Do not update the Superpowers plugin. It is pinned in
`profiles/opencode-personal/opencode.jsonc`. Do not update firstmate here. Use
firstmate's `/updatefirstmate` command from inside a firstmate session.

Use `$ARGUMENTS` as an optional skill name or extra instruction.
