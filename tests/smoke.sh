#!/usr/bin/env bash
# Offline installer tests. Everything runs in a copy of this repo with a throwaway
# HOME, stub commands, and no user Git config, so no real profile is read or changed.
set -uo pipefail

SRC="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)" || exit 1
# Check every step before setting the trap: "cd ''" succeeds, so a failed mktemp
# must never leave TMP set to the caller's directory.
TMP="$(mktemp -d)" || exit 1
[ -n "$TMP" ] && [ -d "$TMP" ] || exit 1
TMP="$(cd -- "$TMP" && pwd -P)" || exit 1 # macOS: /var is a symlink to /private/var
trap 'rm -rf -- "${TMP:?}"' EXIT
[ -z "${SMOKE_SELFTEST:-}" ] || exit 7 # used by the mktemp test below

REPO="$TMP/repo"
STUB="$TMP/bin"
FAILED=0
mkdir -p "$REPO" "$STUB" "$TMP/githome" || exit 1

# Git without the user's config, hooks, or signing.
g() {
  env -i PATH=/usr/bin:/bin HOME="$TMP/githome" GIT_CONFIG_NOSYSTEM=1 \
    GIT_CONFIG_GLOBAL=/dev/null git -c core.hooksPath=/dev/null \
    -c commit.gpgsign=false -c user.name=test -c user.email=test@example.invalid "$@"
}
(cd "$SRC" && g ls-files -z --cached --others --exclude-standard |
  while IFS= read -r -d '' f; do
    if [ -e "$f" ]; then printf '%s\0' "$f"; fi
  done | tar --null -T - -cf -) | tar -xf - -C "$REPO" || exit 1
{ g -C "$REPO" init -q && g -C "$REPO" add -A && g -C "$REPO" commit -qm copy; } || exit 1
. "$REPO/scripts/versions.sh"

for cmd in node npm tmux serena; do
  printf '#!/bin/sh\nexit 0\n' >"$STUB/$cmd"
done
printf '#!/bin/sh\necho "$*" >>"$HOME/npx.log"\n' >"$STUB/npx"
# The claude stub behaves like the real one where it matters: "install" keeps an
# existing version, and only "update" moves it to the marketplace's commit.
#   $HOME/mcp/PROFILE-NAME  an MCP server that exists
#   $HOME/fail              a command prefix that fails
#   $HOME/inst/PLUGIN       the plugin's installed commit
#   $HOME/stuck             "update" reports success but changes nothing
cat >"$STUB/claude" <<'STUB'
#!/bin/sh
dir="${CLAUDE_CONFIG_DIR:-default}"
echo "$dir|$*" >>"$HOME/claude.log"
if [ -e "$HOME/fail" ]; then case "$*" in "$(cat "$HOME/fail")"*) exit 1 ;; esac; fi
mkdir -p "$HOME/inst" "$HOME/mkt"
case "$1 $2 ${3:-}" in
  "--version "*)
    if [ -e "$HOME/version" ]; then cat "$HOME/version"; else echo "2.1.332 (Claude Code)"; fi ;;
  "mcp get "*) [ -e "$HOME/mcp/$(basename "$dir")-$3" ]; exit ;;
  "plugin list "*) if [ -e "$HOME/plugins" ]; then cat "$HOME/plugins"; fi ;;
  "plugin marketplace add")
    case "$4" in
      cursor/plugins@*) echo "${4#*@}" >"$HOME/mkt/cursor-plugins" ;;
      trailofbits/skills@*) echo "${4#*@}" >"$HOME/mkt/trailofbits" ;;
    esac ;;
  "plugin install "* | "plugin update "*)
    if [ -e "$HOME/mkt/${3#*@}" ]; then
      if [ "$2" = update ] && [ -e "$HOME/stuck" ]; then :
      elif [ "$2" = update ] || [ ! -e "$HOME/inst/$3" ]; then cp "$HOME/mkt/${3#*@}" "$HOME/inst/$3"; fi
    fi
    mkdir -p "$dir/plugins"
    {
      printf '{"plugins":{'
      sep=
      for f in "$HOME"/inst/*; do
        [ -e "$f" ] || continue
        printf '%s"%s":[{"scope":"user","gitCommitSha":"%s"}]' "$sep" "$(basename "$f")" "$(cat "$f")"
        sep=,
      done
      printf '}}'
    } >"$dir/plugins/installed_plugins.json" ;;
esac
exit 0
STUB
chmod +x "$STUB"/*

report() { # report STATUS DESCRIPTION
  if [ "$1" -eq 0 ]; then printf 'ok   %s\n' "$2"
  else printf 'FAIL %s\n' "$2"; FAILED=$((FAILED + 1)); fi
}
check() { # check DESCRIPTION COMMAND...
  local name="$1" rc=0; shift
  "$@" >/dev/null 2>&1 || rc=$?
  report "$rc" "$name"
}
exits() { # exits CODE DESCRIPTION COMMAND...: output goes to $OUT
  local want="$1" name="$2" rc=0; shift 2
  OUT="$("$@" 2>&1)" || rc=$?
  if [ "$rc" -eq "$want" ]; then report 0 "$name"; else report 1 "$name (exit $rc, expected $want)"; fi
}
says() { check "$1" grep -qF -- "$2" <<<"$OUT"; }
logged() { grep -q -- "$1" "$2"; }
# The file must exist and not match: a missing file or a bad pattern is a failure.
absent() { local rc=0; [ -f "$2" ] || return 2; grep -Eq -- "$1" "$2" || rc=$?; [ "$rc" -eq 1 ]; }
gone() { [ ! -e "$1" ] && [ ! -L "$1" ]; }
new_home() {
  H="$(mktemp -d "$TMP/home.XXXXXX")" || exit 1
  [ -n "$H" ] && [ -d "$H" ] || exit 1
  mkdir -p "$H/mcp" "$H/inst"
  touch "$H/claude.log" "$H/npx.log"
  C="$H/.claude-work"
  B="$H/.local/state/development-setup/backups"
}
run() { # run [VAR=value...] COMMAND...
  (cd "${RUN_IN:-$REPO}" && env -i PATH="$STUB:/usr/bin:/bin" HOME="$H" \
    GIT_CONFIG_NOSYSTEM=1 "$@")
}
real_dir() { [ -d "$1" ] && [ ! -L "$1" ]; }
regular() { [ -f "$1" ] && [ ! -L "$1" ]; }
private() { regular "$1" && [ -n "$(find "$1" -perm 600)" ]; }
clean() { local s; s="$(g -C "$REPO" status --porcelain)" && [ -z "$s" ]; }
json() { python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(not eval(sys.argv[2]))' "$1" "$2"; }
content() { [ -f "$1" ] && [ "$(cat "$1")" = "$2" ]; }
install_work() { run INSTALL_PLUGINS=0 ./install.sh work; }
sync_settings() { run ./scripts/sync-settings.py "$1" profiles/claude-work/settings.json "$2"; }

echo "# test safety"
mkdir -p "$TMP/self/bin" "$TMP/self/victim"
printf '#!/bin/sh\nexit 1\n' >"$TMP/self/bin/mktemp"
printf '#!/bin/sh\necho called >>"%s"\n' "$TMP/self/rm.log" >"$TMP/self/bin/rm"
chmod +x "$TMP/self/bin"/*
failing_mktemp() {
  (cd "$TMP/self/victim" && env -i PATH="$TMP/self/bin:/usr/bin:/bin" HOME="$TMP/self" \
    SMOKE_SELFTEST=1 bash "$REPO/tests/smoke.sh")
}
exits 1 "these tests stop if mktemp fails" failing_mktemp
check "these tests delete nothing if mktemp fails" gone "$TMP/self/rm.log"

echo "# work: clean install"
new_home
exits 0 "install succeeds" install_work
exits 0 "doctor passes without OpenCode" run ./doctor.sh
check "agents is a real directory" real_dir "$C/agents"
check "commands is a real directory" real_dir "$C/commands"
check "managed agent is linked" test -L "$C/agents/reviewer.md"
check "settings.json is a private regular file" private "$C/settings.json"
touch "$C/agents/probe.md" "$C/commands/probe.md"
check "new profile files stay out of the repo" clean
before="$(cat "$C/settings.json")"
exits 0 "second install succeeds" install_work
check "second install leaves settings unchanged" content "$C/settings.json" "$before"
check "second install makes no backup" gone "$B"
exits 0 "doctor --personal runs its checks" run bash -c './doctor.sh --personal; [ "$?" -eq 1 ]'
says "doctor --personal does not call the work profile missing" "work profile not checked"
chmod 644 "$C/settings.json"
exits 1 "doctor fails when settings are not private" run ./doctor.sh
exits 0 "install makes existing settings private" install_work
check "settings are private again" private "$C/settings.json"
run python3 -I -c 'import json,os
p=os.path.expanduser("~/.claude-work/settings.json"); d=json.load(open(p)); d["permissions"]["deny"]=[]
json.dump(d,open(p,"w"))'
exits 1 "doctor fails when a required rule is missing" run ./doctor.sh

echo "# work: install over the old links"
for layout in repo moved foreign; do
  new_home; mkdir -p "$C" "$H/old/agents" "$H/old/commands/team"
  case "$layout" in
    repo) old="$REPO/profiles/claude-work" ;;
    moved) old="$H/missing" ;;
    foreign) old="$H/old" ;;
  esac
  if [ "$layout" != moved ]; then
    mkdir -p "$old/commands/team"
    echo mine >"$old/agents/my-agent.md"
    echo helper >"$old/agents/helper.txt"
    echo hidden >"$old/agents/.hidden"
    echo deploy >"$old/commands/team/deploy.md"
  fi
  ln -s "$old/agents" "$C/agents"
  ln -s "$old/commands" "$C/commands"
  exits 0 "$layout: install succeeds" install_work
  check "$layout: agents is a real directory" real_dir "$C/agents"
  check "$layout: managed command is linked" test -L "$C/commands/plan.md"
  if [ "$layout" = moved ]; then
    check "$layout: old link is recorded" logged "$C/agents -> $old/agents" "$(find "$B" -name LINKS.txt)"
  else
    check "$layout: own agent is a regular file" regular "$C/agents/my-agent.md"
    check "$layout: other own file is kept" content "$C/agents/helper.txt" helper
    check "$layout: hidden file is kept" content "$C/agents/.hidden" hidden
    check "$layout: nested command is kept" content "$C/commands/team/deploy.md" deploy
    check "$layout: link target is unchanged" content "$old/agents/my-agent.md" mine
  fi
  exits 0 "$layout: doctor passes" run ./doctor.sh
done
exits 1 "manifest check rejects the user's files" run ./scripts/check-profile-files.sh
says "manifest check says not to delete them yet" "Do not delete unexpected files yet"
g -C "$REPO" clean -fdxq profiles
check "repo is clean again" clean

echo "# work: settings merge"
new_home; mkdir -p "$C"
cat >"$H/old.json" <<'JSON'
{"theme": "auto", "enabledPlugins": {"mine@market": true},
 "permissions": {"allow": ["Bash(ls)"], "deny": ["Read(./mine)"]},
 "extraKnownMarketplaces": {"cursor-plugins": {"source": {"source": "github", "repo": "cursor/plugins", "path": "old"}}}}
JSON
cp "$H/old.json" "$H/old.copy"
ln -s "$H/old.json" "$C/settings.json"
exits 0 "install over linked settings succeeds" install_work
check "settings link is now a private file" private "$C/settings.json"
check "file behind the old link is unchanged" cmp "$H/old.json" "$H/old.copy"
check "live settings are kept" json "$C/settings.json" 'd["theme"]=="auto" and d["enabledPlugins"]["mine@market"] and "Bash(ls)" in d["permissions"]["allow"] and "Read(./mine)" in d["permissions"]["deny"]'
check "required settings are added" json "$C/settings.json" '"Read(**/.env)" in d["permissions"]["deny"] and "Bash(git push:*)" in d["permissions"]["ask"]'
check "marketplace source is replaced by the pin" json "$C/settings.json" 'set(d["extraKnownMarketplaces"]["cursor-plugins"]["source"])=={"source","repo","ref"}'
saved="$(find "$B" -name work-settings.json)"
check "backup has the old settings" cmp "$saved" "$H/old.copy"
check "backup is private" private "$saved"
exits 0 "doctor passes" run ./doctor.sh

for bad in '{bad' '' 'null' '[]'; do
  new_home; mkdir -p "$C"; printf '%s' "$bad" >"$C/settings.json"
  ln -s "$REPO/profiles/claude-work/agents" "$C/agents"
  exits 1 "invalid settings ($bad) stop the install" install_work
  check "invalid settings ($bad) are left alone" content "$C/settings.json" "$bad"
  check "nothing else changed ($bad)" test -L "$C/agents"
done
new_home; mkdir -p "$C"; ln -s "$H/missing.json" "$C/settings.json"
exits 1 "a broken settings link stops the install" install_work
check "the broken settings link is kept" test -L "$C/settings.json"

new_home; mkdir -p "$C"
exits 0 "apply creates missing settings" sync_settings apply "$C/settings.json"
exits 0 "check passes after apply" sync_settings check "$C/settings.json"
run python3 -I -c 'import json,os
p=os.path.expanduser("~/.claude-work/settings.json"); d=json.load(open(p)); d["includeCoAuthoredBy"]=0
json.dump(d,open(p,"w"))'
exits 1 "check treats 0 and false as different" sync_settings check "$C/settings.json"
exits 0 "apply fixes a value of the wrong type" sync_settings apply "$C/settings.json"
check "the value is now false" json "$C/settings.json" 'd["includeCoAuthoredBy"] is False'

new_home; mkdir -p "$C"; ln -s "$REPO/profiles/claude-work/agents" "$C/agents"
cp "$REPO/profiles/claude-work/settings.json" "$TMP/settings.committed"
python3 -I -c 'import json,sys
p=sys.argv[1]; d=json.load(open(p)); d["theme"]="dark"; json.dump(d,open(p,"w"))' "$REPO/profiles/claude-work/settings.json"
exits 1 "uncommitted repo settings stop the install" install_work
says "the error points to the upgrade steps" "Before you pull"
check "nothing was changed" test -L "$C/agents"
check "no settings were created" gone "$C/settings.json"
cp "$TMP/settings.committed" "$REPO/profiles/claude-work/settings.json"
check "repo is clean again" clean

echo "# upgrade with Git, uncommitted settings, and the user's own files"
new_home
UP="$TMP/upgrade"
g clone -q "$REPO" "$UP" || exit 1
NEW="$(g -C "$UP" rev-parse HEAD)" || exit 1
# The old commit has the old settings and none of the new scripts.
g -C "$UP" checkout -q --orphan old || exit 1
printf '{\n  "cleanupPeriodDays": 30\n}\n' >"$UP/profiles/claude-work/settings.json"
g -C "$UP" rm -q --cached scripts/detach-profiles.sh profiles/MANIFEST || exit 1
rm -f "$UP/scripts/detach-profiles.sh" "$UP/profiles/MANIFEST"
{ g -C "$UP" add -A && g -C "$UP" commit -qm old; } || exit 1
OLD="$(g -C "$UP" rev-parse HEAD)" || exit 1
TREE="$(g -C "$UP" rev-parse "$NEW^{tree}")" || exit 1
NEXT="$(g -C "$UP" commit-tree -p "$OLD" -m new "$TREE")" || exit 1
O="$H/.config/opencode"
mkdir -p "$C" "$O"
for d in agents commands; do
  ln -s "$UP/profiles/claude-work/$d" "$C/$d"
  ln -s "$UP/profiles/opencode-personal/$d" "$O/$d"
done
ln -s "$UP/profiles/claude-work/settings.json" "$C/settings.json"
ln -s "$UP/profiles/opencode-personal/opencode.jsonc" "$O/opencode.jsonc"
echo '{"theme":"dark","enabledPlugins":{"mine@market":true},"cleanupPeriodDays":365}' >"$C/settings.json"
mkdir -p "$C/commands/team"
echo mine >"$C/agents/my-agent.md"
echo helper >"$C/agents/helper.txt"
echo ignored >"$C/agents/notes.local.json"
echo deploy >"$C/commands/team/deploy.md"
echo personal >"$O/agents/my-personal.md"
exits 1 "Git refuses to update over uncommitted settings" g -C "$UP" merge -q --ff-only "$NEXT"
g -C "$UP" show "$NEXT:scripts/detach-profiles.sh" >"$H/detach.sh" || exit 1
exits 0 "detach succeeds from a single copied file" run bash "$H/detach.sh"
for p in "$C/agents" "$C/commands" "$O/agents" "$O/commands"; do
  check "detached: ${p#"$H"/} is a real directory" real_dir "$p"
done
check "detached settings are private" private "$C/settings.json"
check "the repo still has the uncommitted settings" logged '"dark"' "$UP/profiles/claude-work/settings.json"
check "the repo still has the user's files" content "$UP/profiles/claude-work/agents/my-agent.md" mine
check "the backup has the settings" logged '"dark"' "$(find "$B" -path '*/detach-*/1')"
check "the backup lists the original paths" logged "$C/settings.json -> " "$(find "$B" -name SOURCES.txt)"
exits 0 "detaching again changes nothing" run bash "$H/detach.sh"
says "detaching again says so" "Nothing to detach"
# Only now clean the repo, as the upgrade steps say (here, in a disposable clone).
g -C "$UP" checkout -q -- profiles && g -C "$UP" clean -fdxq profiles
exits 0 "the update now fast-forwards" g -C "$UP" merge -q --ff-only "$NEXT"
RUN_IN="$UP"
exits 0 "work install succeeds after the update" install_work
exits 0 "personal install succeeds after the update" run ./install.sh personal
check "theme and plugins survive" json "$C/settings.json" 'd["theme"]=="dark" and d["enabledPlugins"]["mine@market"] is True'
check "required values win" json "$C/settings.json" 'd["cleanupPeriodDays"]==30'
check "own agent survives" content "$C/agents/my-agent.md" mine
check "other own file survives" content "$C/agents/helper.txt" helper
check "ignored file survives" content "$C/agents/notes.local.json" ignored
check "nested command survives" content "$C/commands/team/deploy.md" deploy
check "own OpenCode agent survives" content "$O/agents/my-personal.md" personal
check "managed files are links again" test -L "$C/agents/reviewer.md" -a -L "$O/agents/reviewer.md"
exits 0 "doctor passes after the upgrade" run ./doctor.sh --work
exits 0 "manifest matches after the upgrade" run ./scripts/check-profile-files.sh
status="$(g -C "$UP" status --porcelain --ignored)" || status=error
check "nothing is left in the repo" test -z "$status"
RUN_IN=""

echo "# detach: failures change nothing"
new_home; mkdir -p "$C" "$H/src/agents"
echo one >"$H/src/agents/one.md"
ln -s "$H/nowhere" "$H/src/agents/broken"
ln -s "$H/src/agents" "$C/agents"
echo '{}' >"$H/src/settings.json"
ln -s "$H/src/settings.json" "$C/settings.json"
exits 1 "detach stops when a file cannot be copied" run ./scripts/detach-profiles.sh
check "the settings link is unchanged" test -L "$C/settings.json"
check "the directory link is unchanged" test -L "$C/agents"
rm -f "$H/src/agents/broken"; ln -s "$H/nowhere" "$C/commands"
exits 1 "detach stops on a broken link" run ./scripts/detach-profiles.sh
check "other links are unchanged" test -L "$C/agents" -a -L "$C/settings.json" -a -L "$C/commands"

echo "# backups, stale links, and other paths"
printf '#!/bin/sh\necho 20000101-000000\n' >"$STUB/date"; chmod +x "$STUB/date"
new_home; mkdir -p "$C" "$H/outside"
mkdir -p "$C/skills"
echo FIRST >"$C/CLAUDE.md"; ln -s "$H/outside" "$C/skills/stow"
exits 0 "first install succeeds" install_work
rm -f "$C/CLAUDE.md" "$C/skills/stow"
echo SECOND >"$C/CLAUDE.md"; ln -s "$H/outside" "$C/skills/stow"
exits 0 "second install in the same second succeeds" install_work
check "both backups are kept" test "FIRST SECOND" = "$(find "$B" -name CLAUDE.md -exec cat {} + | sort | tr '\n' ' ' | sed 's/ $//')"
check "nothing was moved into the outside directory" test -z "$(ls -A "$H/outside")"
check "both outside links are recorded" test 2 = "$(find "$B" -name LINKS.txt -exec cat {} + | grep -c "skills/stow -> $H/outside")"
check "backup directories are private" test -z "$(find "$B" -mindepth 1 -maxdepth 1 ! -perm 700)"
rm -f "$STUB/date"
new_home; mkdir -p "$C/agents"; echo file >"$C/commands"
ln -s "$REPO/profiles/claude-work/agents/gone.md" "$C/agents/gone.md"
mkdir -p "$REPO/profiles/claude-work/skills/demo"
echo demo >"$REPO/profiles/claude-work/skills/demo/SKILL.md"
exits 0 "install succeeds when commands is a regular file" install_work
check "the regular file is backed up" content "$(find "$B" -type f -name commands)" file
check "commands is a real directory" real_dir "$C/commands"
check "stale repo link is removed" gone "$C/agents/gone.md"
check "profile skill is linked" content "$C/skills/demo/SKILL.md" demo
rm -rf "${REPO:?}/profiles/claude-work/skills"

echo "# profile selection"
new_home
exits 0 "install ignores the caller's profile" run INSTALL_PLUGINS=0 CLAUDE_CONFIG_DIR="$H/other" ./install.sh work
says "install says so" "Ignoring CLAUDE_CONFIG_DIR=$H/other"
check "caller's profile is untouched" gone "$H/other"
exits 0 "claude-work runs" run CLAUDE_CONFIG_DIR="$H/other" ./scripts/shell/claude-work hello
says "claude-work says it ignores the caller's profile" "ignoring CLAUDE_CONFIG_DIR=$H/other"
check "claude-work uses the work profile" grep -qx "$C|hello" "$H/claude.log"
exits 0 "claude-work runs without the old variable" run ./scripts/shell/claude-work quiet
check "claude-work prints no warning without it" test -z "$OUT"
mkdir -p "$H/fm/.git" "$H/fmhome"
exits 0 "fm-work runs" run CLAUDE_CONFIG_DIR="$H/other" FIRSTMATE_ROOT="$H/fm" FIRSTMATE_WORK_HOME="$H/fmhome" ./scripts/shell/fm-work hi
says "fm-work says it ignores the caller's profile" "ignoring CLAUDE_CONFIG_DIR=$H/other"
check "fm-work uses the work profile" grep -qx "$C|hi" "$H/claude.log"
exits 0 "work skills install succeeds" run CLAUDE_CONFIG_DIR="$H/other" ./install.sh skills --target work
check "work skills install ignores the caller's profile" gone "$H/other"
exits 0 "doctor ignores the caller's profile" run CLAUDE_CONFIG_DIR="$H/other" ./doctor.sh
exits 0 "explicit override works" run INSTALL_PLUGINS=0 CLAUDE_WORK_CONFIG_DIR="$H/custom dir" ./install.sh work
says "install explains how to keep the override" "export CLAUDE_WORK_CONFIG_DIR="
check "override directory is used" test -f "$H/custom dir/settings.json"

echo "# plugins and skills"
PINNED="pstack@cursor-plugins property-based-testing@trailofbits differential-review@trailofbits"
new_home; echo OLD >"$H/inst/pstack@cursor-plugins"
exits 0 "install with plugins succeeds" run ./install.sh work
says "install reports success" "Plugins are installed for the work profile"
check "pstack marketplace is pinned" grep -qx "$C|plugin marketplace add cursor/plugins@$PSTACK_REF" "$H/claude.log"
check "Trail of Bits marketplace is pinned" grep -qx "$C|plugin marketplace add trailofbits/skills@$TRAILOFBITS_REF" "$H/claude.log"
check "an older pstack is moved to the pin" content "$H/inst/pstack@cursor-plugins" "$PSTACK_REF"
for p in property-based-testing differential-review; do
  check "$p is at the pin" content "$H/inst/$p@trailofbits" "$TRAILOFBITS_REF"
done
check "pr-review-toolkit is not installed" absent pr-review-toolkit "$H/claude.log"
check "only the chosen Trail of Bits plugins are installed" test 2 = "$(grep -c 'plugin install .*@trailofbits' "$H/claude.log")"
exits 0 "doctor passes" run ./doctor.sh
for p in $PINNED; do says "doctor confirms $p" "$p is at its pin"; done
echo second-opinion@trailofbits >"$H/plugins"
exits 0 "doctor still passes with second-opinion" run ./doctor.sh
says "doctor warns about second-opinion at work" "plugin second-opinion can send code"
run python3 -I -c 'import json,os
p=os.path.expanduser("~/.claude-work/settings.json"); d=json.load(open(p))
d["enabledPlugins"]={"pstack@cursor-plugins": False}; json.dump(d,open(p,"w"))'
exits 0 "doctor passes with a plugin turned off" run ./doctor.sh
says "doctor says the plugin is turned off" "pstack@cursor-plugins is at its pin but turned off"
sed "s/$PSTACK_REF/OLD/" "$C/plugins/installed_plugins.json" >"$H/json" && cp "$H/json" "$C/plugins/installed_plugins.json"
exits 1 "doctor fails when a plugin is not at its pin" run ./doctor.sh
says "doctor names the plugin" "plugin pstack@cursor-plugins is not at its pin"
echo '{"plugins":[]}' >"$C/plugins/installed_plugins.json"
exits 0 "doctor does not fail on an unknown record format" run ./doctor.sh
says "doctor does not claim the pin is correct" "its version cannot be checked"

for failure in "plugin marketplace add cursor/plugins" "plugin update pstack" "plugin install pyright-lsp"; do
  new_home; echo OLD >"$H/inst/pstack@cursor-plugins"; echo "$failure" >"$H/fail"
  exits 1 "install fails if '$failure' fails" run ./install.sh work
  says "install says older plugins may be in use" "Older plugin versions may still be in use"
  printf '%s\n' "$OUT" >"$H/out"
  check "install does not report success" absent "Plugins are installed for" "$H/out"
done
new_home; echo OLD >"$H/inst/pstack@cursor-plugins"; touch "$H/stuck"
exits 1 "install fails if an update succeeds but stays off the pin" run ./install.sh work
says "install names the plugin that is off its pin" "pstack@cursor-plugins is not confirmed at its pin"
new_home; echo "plugin marketplace add" >"$H/fail"
exits 1 "install fails if no marketplace can be pinned" run ./install.sh work
check "no pinned plugin is installed or updated" absent 'plugin (install|update) .*@(cursor-plugins|trailofbits)' "$H/claude.log"
for version in "2.1.323 (Claude Code)" "2.1.99" "1.9.999" "unknown"; do
  new_home; echo "$version" >"$H/version"
  exits 1 "install fails with Claude Code '$version'" run ./install.sh work
  says "install names the minimum version" "need Claude Code $CLAUDE_MIN_VERSION or later"
  check "nothing pinned is added" absent 'cursor/plugins|trailofbits' "$H/claude.log"
done
for version in "2.1.324" "2.1.1000" "2.10.0" "3.0.0"; do
  new_home; echo "$version" >"$H/version"
  exits 0 "install succeeds with Claude Code $version" run ./install.sh work
done

new_home
exits 0 "OpenCode skills install succeeds" run ./install.sh skills
check "OpenCode pstack is pinned" grep -q "^-y skills@$SKILLS_CLI_VERSION add https://github.com/cursor/plugins/tree/$PSTACK_REF/pstack " "$H/npx.log"
for p in property-based-testing differential-review; do
  check "OpenCode $p is pinned" grep -q "^-y skills@$SKILLS_CLI_VERSION add trailofbits/skills@$TRAILOFBITS_REF .*--skill $p --yes" "$H/npx.log"
done
check "every skills command uses the pinned CLI" test "$(wc -l <"$H/npx.log")" -eq "$(grep -c "^-y skills@$SKILLS_CLI_VERSION " "$H/npx.log")"

echo "# Claude tools"
new_home; mkdir -p "$C" "$H/other"; touch "$H/mcp/.claude-work-context7"
exits 0 "tools install succeeds" run CLAUDE_CONFIG_DIR="$H/other" ./scripts/install-claude-tools.sh
check "existing work Context7 is kept" absent 'mcp remove' "$H/claude.log"
check "existing work Context7 is not added twice" absent "^$C\\|mcp add .*context7" "$H/claude.log"
check "installed work profile gets Serena" grep -q "^$C|mcp add .*serena" "$H/claude.log"
check "default profile gets Context7" grep -q '^default|mcp add .*context7' "$H/claude.log"
check "caller's profile gets no tools" absent "^$H/other\\|" "$H/claude.log"
new_home; mkdir -p "$C"
exits 0 "tools install with a work profile succeeds" run ./scripts/install-claude-tools.sh
check "installed work profile gets Context7" grep -q "^$C|mcp add .*context7" "$H/claude.log"
new_home
exits 0 "tools install without a work profile succeeds" run ./scripts/install-claude-tools.sh
check "work tools are skipped without a work profile" absent "^$C\\|" "$H/claude.log"
new_home; mkdir -p "$C"
exits 0 "tools install for the default profile succeeds" run CLAUDE_TOOL_TARGETS=default ./scripts/install-claude-tools.sh
check "CLAUDE_TOOL_TARGETS can leave out work" absent "^$C\\|" "$H/claude.log"

echo "# personal"
new_home; O="$H/.config/opencode"
exits 1 "doctor fails when nothing is installed" run ./doctor.sh
says "doctor says nothing is installed" "no profile is installed"
exits 0 "install succeeds" run ./install.sh personal
exits 1 "doctor needs opencode for the personal profile" run ./doctor.sh --personal
says "doctor names opencode" "opencode is missing"
printf '#!/bin/sh\nexit 0\n' >"$STUB/opencode"; chmod +x "$STUB/opencode"
exits 0 "doctor passes" run ./doctor.sh --personal
touch "$O/agents/probe.md" "$O/commands/probe.md"
check "new OpenCode files stay out of the repo" clean
rm -f "$STUB/opencode"
new_home; O="$H/.config/opencode"; mkdir -p "$O"
ln -s "$REPO/profiles/opencode-personal/commands" "$O/commands"
mkdir -p "$O/commands/team"; echo mine >"$O/commands/team/mine.txt"
exits 0 "install over the old OpenCode link succeeds" run ./install.sh personal
check "own OpenCode file is kept" content "$O/commands/team/mine.txt" mine
check "OpenCode commands is a real directory" real_dir "$O/commands"
g -C "$REPO" clean -fdxq profiles

echo "# pins and manifest"
for pin in cursor-plugins:PSTACK_REF trailofbits:TRAILOFBITS_REF; do
  name="${pin#*:}"; ref="${!name}"
  check "$name is a full commit" grep -Eqx '[0-9a-f]{40}' <<<"$ref"
  check "$name matches settings.json" json "$REPO/profiles/claude-work/settings.json" "d['extraKnownMarketplaces']['${pin%%:*}']['source']['ref']=='$ref'"
done
check "work profile asks before AWS CLI commands" json "$REPO/profiles/claude-work/settings.json" '"Bash(aws:*)" in d["permissions"]["ask"]'
uses="$(grep -REh '^[[:space:]]*(- )?uses:' "$REPO/.github/workflows")" || uses=""
check "workflows use actions" test -n "$uses"
check "every workflow action is pinned to a full commit" test -z "$(grep -Ev 'uses: [^ @]+@[0-9a-f]{40}( |$)' <<<"$uses")"
latest="$(grep -rl 'skills@latest' "$REPO/scripts" "$REPO/docs" "$REPO/README.md" "$REPO/profiles")"
check "the skills CLI is never unpinned" test 1 -eq "$?" -a -z "$latest"
check "there is no unlocked pnpm install" absent 'pnpm install *\)' "$REPO/scripts/install-dsh.sh"
exits 0 "manifest matches profiles" run ./scripts/check-profile-files.sh
touch "$REPO/profiles/claude-work/agents/extra.md"
exits 1 "manifest check rejects an extra file" run ./scripts/check-profile-files.sh
rm -f "$REPO/profiles/claude-work/agents/extra.md"

printf '\n%d failure(s)\n' "$FAILED"
[ "$FAILED" -eq 0 ]
