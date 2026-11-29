#!/usr/bin/env bash
# Fail when profiles/ differs from profiles/MANIFEST, so files written there by a
# tool are not committed by accident. Also works as a pre-commit hook:
#   ln -s ../../scripts/check-profile-files.sh .git/hooks/pre-commit
set -euo pipefail

cd -- "$(git rev-parse --show-toplevel)"
if ! diff -u profiles/MANIFEST <(find profiles ! -type d ! -name MANIFEST ! -name .DS_Store | LC_ALL=C sort); then
  echo "profiles/ does not match profiles/MANIFEST (+ is unexpected, - is missing)." >&2
  echo "Do not delete unexpected files yet: they may be the only copy of your own agents" >&2
  echo "or commands. Run scripts/detach-profiles.sh, check that your files are in the live" >&2
  echo "profile, and only then move them out of the repo. Update the manifest only for" >&2
  echo "files you intend to commit." >&2
  exit 1
fi
