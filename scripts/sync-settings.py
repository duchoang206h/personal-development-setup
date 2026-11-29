#!/usr/bin/env python3
"""Merge the repo's required Claude settings into a live settings file.

usage: sync-settings.py validate|check|apply REQUIRED LIVE

Required values win, except that lists gain missing entries and keep the rest. A
marketplace "source" is replaced whole. All other live settings are kept.

validate  exits nonzero if either file cannot be used; changes nothing
check     exits 1 unless LIVE is a regular file with mode 0600 and every
          required setting
apply     makes "check" pass; replaces a symlink without changing its target

Close Claude Code first: a change it saves during "apply" can be lost.
"""

import json
import os
import stat
import sys
import tempfile


def same(a, b):
    """Compare as JSON, where false and 0 differ (in Python they are equal)."""
    return json.dumps(a, sort_keys=True) == json.dumps(b, sort_keys=True)


def merge(required, live, key=None):
    if key != "source" and isinstance(required, dict) and isinstance(live, dict):
        return {**live, **{k: merge(v, live.get(k), k) for k, v in required.items()}}
    if isinstance(required, list) and isinstance(live, list):
        return live + [r for r in required if not any(same(r, item) for item in live)]
    return required


def load(path):
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    if not isinstance(data, dict):
        raise ValueError(f"{path}: expected a JSON object")
    return data


def main():
    if len(sys.argv) != 4 or sys.argv[1] not in ("validate", "check", "apply"):
        sys.exit(__doc__)
    mode, required_path, live_path = sys.argv[1:]
    try:
        required = load(required_path)
        # lexists is true for a broken symlink, so load() then fails instead of
        # treating the settings as missing.
        live = load(live_path) if os.path.lexists(live_path) else None
    except (OSError, ValueError) as exc:
        sys.exit(f"cannot read settings: {exc}")
    if mode == "validate":
        return

    merged = merge(required, live or {})
    private = False
    if live is not None:
        info = os.lstat(live_path)
        private = stat.S_ISREG(info.st_mode) and stat.S_IMODE(info.st_mode) == 0o600
    done = live is not None and private and same(merged, live)
    if mode == "check":
        sys.exit(0 if done else 1)
    if done:
        return
    # mkstemp creates the file with mode 0600.
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(os.path.abspath(live_path)), prefix=".settings.")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(merged, f, indent=2, ensure_ascii=False)
            f.write("\n")
        os.replace(tmp, live_path)  # replaces a symlink, not its target
    except BaseException:
        os.unlink(tmp)
        raise


main()
