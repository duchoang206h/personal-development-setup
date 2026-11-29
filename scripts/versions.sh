#!/usr/bin/env bash
# Pinned versions. Review the upstream diff before changing one.
# shellcheck disable=SC2034  # used by scripts that source this file

# Marketplace commits. Keep each one equal to its "ref" in
# profiles/claude-work/settings.json; tests/smoke.sh checks this.
PSTACK_REF="aaeb0ea3a0584995aa8f55ce44c6c5259414b896"
TRAILOFBITS_REF="149d7b21f4067765b82e67029730b42d228ef4b4"
# First Claude Code version that can pin a marketplace to a commit.
CLAUDE_MIN_VERSION="2.1.324"
SKILLS_CLI_VERSION="1.9.1"
