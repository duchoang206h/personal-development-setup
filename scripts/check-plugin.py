#!/usr/bin/env python3
"""Check that an installed Claude plugin is at its pinned commit.

usage: check-plugin.py CONFIG_DIR PLUGIN@MARKETPLACE COMMIT

Exit codes: 0 at the pin, 3 at another commit, 4 not installed or cannot be
checked, 5 at the pin but disabled. This reads Claude Code's own records, whose
format may change; anything unexpected is reported as 4, never as 0.
"""

import json
import os
import sys


def main():
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    config, plugin, commit = sys.argv[1:]
    try:
        with open(os.path.join(config, "plugins", "installed_plugins.json"), encoding="utf-8") as f:
            entries = json.load(f)["plugins"][plugin]
        commits = [e["gitCommitSha"] for e in entries if e.get("scope") == "user"]
    except (OSError, ValueError, KeyError, TypeError, AttributeError):
        sys.exit(4)
    if not commits or not all(isinstance(c, str) and c for c in commits):
        sys.exit(4)
    if any(c != commit for c in commits):
        sys.exit(3)
    try:
        with open(os.path.join(config, "settings.json"), encoding="utf-8") as f:
            enabled = json.load(f).get("enabledPlugins", {}).get(plugin)
    except (OSError, ValueError, AttributeError):
        sys.exit(4)
    sys.exit(5 if enabled is False else 0)


main()
