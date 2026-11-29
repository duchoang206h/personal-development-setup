#!/usr/bin/env bash
# Fail when profiles/ differs from profiles/MANIFEST, so files written there by a
# tool are not committed by accident. Also works as a pre-commit hook:
#   ln -s ../../scripts/check-profile-files.sh .git/hooks/pre-commit
set -euo pipefail

cd -- "$(git rev-parse --show-toplevel)"
if ! diff -u profiles/MANIFEST <(find profiles ! -type d ! -name MANIFEST ! -name .DS_Store | LC_ALL=C sort); then
  echo "profiles/ does not match profiles/MANIFEST (+ is unexpected, - is missing)." >&2
  echo "Remove unexpected files. Update the manifest only for changes you intend to commit." >&2
  exit 1
fi
