#!/usr/bin/env python3
"""Merge the repo's required Claude settings into a live settings file.

usage: sync-settings.py apply|check REQUIRED LIVE

Required values win, except that lists gain missing entries and keep the rest. A
marketplace "source" is replaced whole. All other live settings are kept. "apply"
always leaves a private regular file, even if LIVE was a symlink. "check" exits 1
if LIVE is a symlink or lacks a required setting.
"""

import json
import os
import sys
import tempfile


def merge(required, live, key=None):
    if key != "source" and isinstance(required, dict) and isinstance(live, dict):
        return {**live, **{k: merge(v, live.get(k), k) for k, v in required.items()}}
    if isinstance(required, list) and isinstance(live, list):
        return live + [item for item in required if item not in live]
    return required


def load(path):
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    if not isinstance(data, dict):
        raise ValueError("expected a JSON object")
    return data


def main():
    if len(sys.argv) != 4 or sys.argv[1] not in ("apply", "check"):
        sys.exit(__doc__)
    mode, required_path, live_path = sys.argv[1:]
    try:
        required = load(required_path)
        live = load(live_path) if os.path.exists(live_path) else {}
    except (OSError, ValueError) as exc:
        sys.exit(f"cannot read settings: {exc}")
    merged = merge(required, live)
    linked = os.path.islink(live_path)

    if mode == "check":
        sys.exit(0 if merged == live and not linked else 1)
    if merged == live and not linked:
        return
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(live_path), prefix=".settings.")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(merged, f, indent=2, ensure_ascii=False)
            f.write("\n")
        os.replace(tmp, live_path)  # replaces a symlink, not its target
    except BaseException:
        os.unlink(tmp)
        raise


main()
