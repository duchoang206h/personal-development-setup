#!/usr/bin/env bash
# Offline installer tests. Everything runs in a copy of this repo with a throwaway
# HOME and stub commands, so no real profile is read or changed.
set -uo pipefail

SRC="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(cd -- "$(mktemp -d)" && pwd -P)" # macOS: /var is a symlink to /private/var
trap 'rm -rf "$TMP"' EXIT
REPO="$TMP/repo"
STUB="$TMP/bin"
FAILED=0
mkdir -p "$REPO" "$STUB"
(cd "$SRC" && git ls-files -z --cached --others --exclude-standard |
  while IFS= read -r -d '' f; do
    if [ -e "$f" ]; then printf '%s\0' "$f"; fi
  done | tar --null -T - -cf -) | tar -xf - -C "$REPO"
git -C "$REPO" init -q
git -C "$REPO" add -A
git -C "$REPO" -c user.name=test -c user.email=test@example.invalid commit -qm copy

for cmd in node npm tmux serena; do
  printf '#!/bin/sh\nexit 0\n' >"$STUB/$cmd"
done
printf '#!/bin/sh\necho "$*" >>"$HOME/npx.log"\n' >"$STUB/npx"
# "mcp get NAME" succeeds when $HOME/mcp/<profile dir>-NAME exists.
cat >"$STUB/claude" <<'STUB'
#!/bin/sh
dir="${CLAUDE_CONFIG_DIR:-default}"
echo "$dir|$*" >>"$HOME/claude.log"
if [ "$1 $2 $3" = "plugin marketplace add" ] && [ -e "$HOME/no-marketplace" ]; then exit 1; fi
if [ "$1 $2" = "plugin list" ] && [ -e "$HOME/plugins" ]; then cat "$HOME/plugins"; fi
if [ "$1 $2" = "mcp get" ]; then [ -e "$HOME/mcp/$(basename "$dir")-$3" ]; exit; fi
exit 0
STUB
chmod +x "$STUB"/*

check() { # check DESCRIPTION COMMAND...
  local name="$1"; shift
  if "$@" >/dev/null 2>&1; then printf 'ok   %s\n' "$name"
  else printf 'FAIL %s\n' "$name"; FAILED=$((FAILED + 1)); fi
}
not() { ! "$@"; }
new_home() { H="$(mktemp -d "$TMP/home.XXXXXX")"; mkdir -p "$H/mcp"; touch "$H/claude.log"; }
run() { # run [VAR=value...] COMMAND...
  (cd "$REPO" && env -i PATH="$STUB:/usr/bin:/bin" HOME="$H" "$@")
}
real_dir() { [ -d "$1" ] && [ ! -L "$1" ]; }
regular() { [ -f "$1" ] && [ ! -L "$1" ]; }
clean() { [ -z "$(git -C "$REPO" status --porcelain)" ]; }
json() { python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(not eval(sys.argv[2]))' "$1" "$2"; }
install_work() { run INSTALL_PLUGINS=0 ./install.sh work; }

echo "# work: clean install"
new_home; C="$H/.claude-work"
check "install succeeds" install_work
check "doctor passes without OpenCode" run ./doctor.sh
check "agents is a real directory" real_dir "$C/agents"
check "commands is a real directory" real_dir "$C/commands"
check "settings.json is a regular file" regular "$C/settings.json"
check "settings.json is private" test -n "$(find "$C/settings.json" -perm 600 2>/dev/null)"
touch "$C/agents/probe.md" "$C/commands/probe.md"
check "new profile files stay out of the repo" clean
rm -f "$REPO"/profiles/claude-work/*/probe.md
before="$(cat "$C/settings.json")"
check "second install succeeds" install_work
check "second install leaves settings unchanged" test "$before" = "$(cat "$C/settings.json")"
check "second install makes no backup" not test -d "$H/.local/state/development-setup/backups"
run INSTALL_PLUGINS=0 python3 -c 'import json,os
p=os.path.expanduser("~/.claude-work/settings.json"); d=json.load(open(p)); d["permissions"]["deny"]=[]; json.dump(d,open(p,"w"))'
check "doctor fails when a required rule is missing" not run ./doctor.sh

echo "# work: upgrade from directory symlinks"
new_home; C="$H/.claude-work"; mkdir -p "$C"
ln -s "$REPO/profiles/claude-work/agents" "$C/agents"
ln -s "$REPO/profiles/claude-work/commands" "$C/commands"
cat >"$H/old.json" <<'JSON'
{"theme": "auto", "enabledPlugins": {"mine@market": true},
 "permissions": {"allow": ["Bash(ls)"], "deny": ["Read(./mine)"]},
 "extraKnownMarketplaces": {"cursor-plugins": {"source": {"source": "github", "repo": "cursor/plugins", "path": "old"}}}}
JSON
cp "$H/old.json" "$H/old.copy"
ln -s "$H/old.json" "$C/settings.json"
check "upgrade succeeds" install_work
check "old agents link is now a directory" real_dir "$C/agents"
check "old settings link is now a file" regular "$C/settings.json"
check "file behind the old link is unchanged" cmp "$H/old.json" "$H/old.copy"
check "live settings are kept" json "$C/settings.json" 'd["theme"]=="auto" and d["enabledPlugins"]["mine@market"] and "Bash(ls)" in d["permissions"]["allow"] and "Read(./mine)" in d["permissions"]["deny"]'
check "required settings are added" json "$C/settings.json" '"Read(**/.env)" in d["permissions"]["deny"] and "Bash(git push:*)" in d["permissions"]["ask"]'
check "marketplace source is replaced by the pin" json "$C/settings.json" 'set(d["extraKnownMarketplaces"]["cursor-plugins"]["source"])=={"source","repo","ref"}'
touch "$C/agents/probe.md"
check "upgraded profile stays out of the repo" clean
rm -f "$REPO"/profiles/claude-work/agents/probe.md
check "old settings are backed up" test -n "$(find "$H/.local/state" -name 'work-settings.json' 2>/dev/null)"
check "doctor passes after the upgrade" run ./doctor.sh

echo "# work: bad JSON, stale links, foreign links, skills"
new_home; C="$H/.claude-work"; mkdir -p "$C"; echo '{bad' >"$C/settings.json"
check "invalid settings stop the install" not install_work
check "invalid settings are left alone" test '{bad' = "$(cat "$C/settings.json")"
new_home; C="$H/.claude-work"; mkdir -p "$C/agents" "$H/foreign"
ln -s "$REPO/profiles/claude-work/agents/gone.md" "$C/agents/gone.md"
ln -s "$H/foreign" "$C/commands"
mkdir -p "$REPO/profiles/claude-work/skills/demo"; echo demo >"$REPO/profiles/claude-work/skills/demo/SKILL.md"
check "install succeeds" install_work
check "stale repo link is removed" not test -L "$C/agents/gone.md"
check "foreign link target is untouched" test -z "$(ls -A "$H/foreign")"
check "foreign link is backed up" test -n "$(find "$H/.local/state" -type l -name commands 2>/dev/null)"
check "profile skill is linked" test -f "$C/skills/demo/SKILL.md"
rm -rf "$REPO/profiles/claude-work/skills"

echo "# profile selection"
new_home
check "install ignores the caller's profile" run INSTALL_PLUGINS=0 CLAUDE_CONFIG_DIR="$H/other" ./install.sh work
check "caller's profile is untouched" not test -e "$H/other"
run CLAUDE_CONFIG_DIR="$H/other" ./scripts/shell/claude-work hello >/dev/null 2>&1
check "claude-work ignores the caller's profile" grep -qx "$H/.claude-work|hello" "$H/claude.log"
mkdir -p "$H/fm/.git" "$H/fmhome"
run CLAUDE_CONFIG_DIR="$H/other" FIRSTMATE_ROOT="$H/fm" FIRSTMATE_WORK_HOME="$H/fmhome" ./scripts/shell/fm-work hi >/dev/null 2>&1
check "fm-work ignores the caller's profile" grep -qx "$H/.claude-work|hi" "$H/claude.log"
run CLAUDE_CONFIG_DIR="$H/other" ./install.sh skills --target work >/dev/null 2>&1
check "skills install ignores the caller's profile" not test -e "$H/other"
check "doctor ignores the caller's profile" run CLAUDE_CONFIG_DIR="$H/other" ./doctor.sh
check "explicit override works" run INSTALL_PLUGINS=0 CLAUDE_WORK_CONFIG_DIR="$H/custom" ./install.sh work
check "override directory is used" test -f "$H/custom/settings.json"

echo "# plugins and skills"
. "$REPO/scripts/versions.sh"
new_home; C="$H/.claude-work"
check "install with plugins succeeds" run ./install.sh work
check "pstack marketplace is pinned" grep -qx "$C|plugin marketplace add cursor/plugins@$PSTACK_REF" "$H/claude.log"
check "Trail of Bits marketplace is pinned" grep -qx "$C|plugin marketplace add trailofbits/skills@${TRAILOFBITS_REF:-unset}" "$H/claude.log"
for p in pstack@cursor-plugins property-based-testing@trailofbits differential-review@trailofbits; do
  check "$p is installed" grep -qx "$C|plugin install $p --scope user" "$H/claude.log"
  check "$p is moved to the pin" grep -qx "$C|plugin update $p --scope user" "$H/claude.log"
done
check "pr-review-toolkit is not installed" not grep -q pr-review-toolkit "$H/claude.log"
check "only the chosen Trail of Bits plugins are installed" test 2 = "$(grep -c 'plugin install .*@trailofbits' "$H/claude.log")"
echo second-opinion@trailofbits >"$H/plugins"
check "doctor warns about second-opinion at work" bash -c 'grep -q "second-opinion" <<<"$1"' _ "$(run ./doctor.sh 2>&1)"
new_home; touch "$H/no-marketplace"
run ./install.sh work >/dev/null 2>&1
check "no pinned plugin is installed if pinning fails" not grep -Eq 'plugin (install|update) .*@(cursor-plugins|trailofbits)' "$H/claude.log"
new_home
check "OpenCode skills install succeeds" run ./install.sh skills
for p in property-based-testing differential-review; do
  check "OpenCode $p is pinned" grep -q "add trailofbits/skills@${TRAILOFBITS_REF:-unset} .*--skill $p --yes" "$H/npx.log"
done

echo "# Claude tools"
new_home; mkdir -p "$H/.claude-work" "$H/other"; touch "$H/mcp/.claude-work-context7"
check "tools install succeeds" run CLAUDE_CONFIG_DIR="$H/other" ./scripts/install-claude-tools.sh
check "existing work Context7 is kept" not grep -q 'mcp remove' "$H/claude.log"
check "existing work Context7 is not added twice" not grep -q "^$H/.claude-work|mcp add .*context7" "$H/claude.log"
check "installed work profile gets Serena" grep -q "^$H/.claude-work|mcp add .*serena" "$H/claude.log"
check "default profile gets Context7" grep -q '^default|mcp add .*context7' "$H/claude.log"
check "caller's profile gets no tools" not grep -q "^$H/other|" "$H/claude.log"
new_home; mkdir -p "$H/.claude-work"
run ./scripts/install-claude-tools.sh >/dev/null 2>&1
check "installed work profile gets Context7" grep -q "^$H/.claude-work|mcp add .*context7" "$H/claude.log"
new_home
run ./scripts/install-claude-tools.sh >/dev/null 2>&1
check "work tools are skipped without a work profile" not grep -q "^$H/.claude-work|" "$H/claude.log"
new_home; mkdir -p "$H/.claude-work"
run CLAUDE_TOOL_TARGETS=default ./scripts/install-claude-tools.sh >/dev/null 2>&1
check "CLAUDE_TOOL_TARGETS can leave out work" not grep -q "^$H/.claude-work|" "$H/claude.log"

echo "# personal"
new_home
check "doctor fails when nothing is installed" not run ./doctor.sh
check "install succeeds" run ./install.sh personal
check "doctor needs opencode for the personal profile" not run ./doctor.sh --personal
printf '#!/bin/sh\nexit 0\n' >"$STUB/opencode"; chmod +x "$STUB/opencode"
check "doctor passes" run ./doctor.sh --personal
touch "$H/.config/opencode/agents/probe.md" "$H/.config/opencode/commands/probe.md"
check "new OpenCode files stay out of the repo" clean
rm -f "$REPO"/profiles/opencode-personal/*/probe.md "$STUB/opencode"

echo "# pins and manifest"
check "pstack pin matches in script and settings" run bash -c '
  . scripts/versions.sh && [ "${#PSTACK_REF}" -eq 40 ] && grep -q "\"ref\": \"$PSTACK_REF\"" profiles/claude-work/settings.json'
check "Trail of Bits pin matches in script and settings" run bash -c '
  . scripts/versions.sh && [ "${#TRAILOFBITS_REF}" -eq 40 ] && grep -q "\"ref\": \"$TRAILOFBITS_REF\"" profiles/claude-work/settings.json'
check "work profile asks before AWS CLI commands" json "$REPO/profiles/claude-work/settings.json" '"Bash(aws:*)" in d["permissions"]["ask"]'
check "workflow actions are pinned by commit" not grep -REq 'uses: [^ ]+@v?[0-9.]+( |$)' "$REPO/.github/workflows"
check "no unpinned skills CLI" not grep -rq 'skills@latest' "$REPO/scripts" "$REPO/docs" "$REPO/README.md" "$REPO/profiles"
check "no unlocked pnpm install" not grep -Eq 'pnpm install *\)' "$REPO/scripts/install-dsh.sh"
check "manifest matches profiles" run ./scripts/check-profile-files.sh
touch "$REPO/profiles/claude-work/agents/extra.md"
check "manifest check rejects an extra file" not run ./scripts/check-profile-files.sh
rm -f "$REPO/profiles/claude-work/agents/extra.md"

printf '\n%d failure(s)\n' "$FAILED"
[ "$FAILED" -eq 0 ]
