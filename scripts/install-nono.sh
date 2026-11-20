#!/usr/bin/env bash
# Install the nono agent runtime sandbox.
set -euo pipefail
# shellcheck source=scripts/lib.sh
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

VERSION="${NONO_VERSION:-v0.80.0}"
INSTALL_DIR="${NONO_INSTALL_DIR:-$HOME/.local/bin}"

check_target_platform
require curl
require tar

case "$(uname -s)" in
  Linux)  TARGET_OS="unknown-linux-gnu" ;;
  Darwin) TARGET_OS="apple-darwin" ;;
  *) die "unsupported OS: $(uname -s)" ;;
esac

case "$(uname -m)" in
  x86_64|amd64)  TARGET_ARCH="x86_64" ;;
  arm64|aarch64) TARGET_ARCH="aarch64" ;;
  *) die "unsupported architecture: $(uname -m)" ;;
esac

ASSET="nono-${VERSION}-${TARGET_ARCH}-${TARGET_OS}.tar.gz"
BASE="https://github.com/nolabs-ai/nono/releases/download/${VERSION}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT INT TERM

log "Downloading nono ${VERSION} (${TARGET_ARCH}-${TARGET_OS})"
curl -fsSL "$BASE/$ASSET" -o "$TMP/$ASSET"
curl -fsSL "$BASE/SHA256SUMS.txt" -o "$TMP/SHA256SUMS.txt"

EXPECTED="$(awk -v asset="$ASSET" '$2 == asset { print $1 }' "$TMP/SHA256SUMS.txt")"
[ -n "$EXPECTED" ] || die "no checksum found for $ASSET"
if have sha256sum; then
  ACTUAL="$(sha256sum "$TMP/$ASSET" | awk '{ print $1 }')"
elif have shasum; then
  ACTUAL="$(shasum -a 256 "$TMP/$ASSET" | awk '{ print $1 }')"
else
  die "need sha256sum or shasum to verify the download"
fi
[ "$EXPECTED" = "$ACTUAL" ] || die "checksum mismatch for $ASSET"

tar -xzf "$TMP/$ASSET" -C "$TMP"
[ -f "$TMP/nono" ] || die "nono binary not found in archive"
mkdir -p "$INSTALL_DIR"
install -m 0755 "$TMP/nono" "$INSTALL_DIR/nono"

log "Installed nono to $INSTALL_DIR/nono"
NONO_BIN="$INSTALL_DIR/nono"
"$NONO_BIN" --version

if [ "${NONO_SKIP_OPENCODE_PACK:-0}" = "1" ]; then
  log "Skipping the nono OpenCode pack"
elif "$NONO_BIN" list --installed 2>/dev/null | grep -q '^nolabs-ai/opencode'; then
  log "nono OpenCode pack is already installed"
else
  log "Installing the nono OpenCode pack"
  "$NONO_BIN" pull nolabs-ai/opencode
fi

if [ "${NONO_SKIP_CLAUDE_PACK:-0}" = "1" ]; then
  log "Skipping the nono Claude Code pack"
elif "$NONO_BIN" list --installed 2>/dev/null | grep -q '^nolabs-ai/claude[[:space:]]'; then
  log "nono Claude Code pack is already installed"
else
  log "Installing the nono Claude Code pack"
  "$NONO_BIN" pull nolabs-ai/claude
fi

path_note
log "Try: nono run --profile nolabs-ai/opencode -- opencode --standalone"
log "Try: nono run --profile nolabs-ai/claude -- claude"
