# Agent tools

This page covers the optional agent tools: nono, Serena, and Context7. All
three are optional. They are set up for both the personal OpenCode profile and
Claude Code, so the agent can use them when a task needs them.

## Install

Run the personal profile install first:

```sh
./install.sh personal
```

Then install the local tools:

```sh
./install.sh tools
```

`install.sh tools` installs the nono binary with the nono OpenCode and Claude
Code packs, installs Serena with `uv`, registers the Serena and Context7 MCP
servers with the default Claude Code profile, and runs the doctor. Context7 is a remote Model
Context Protocol (MCP) server. It needs no local install. The personal profile
configuration already contains the Context7 entry.

### Claude Code

`scripts/install-claude-tools.sh` adds `serena` and `context7` as user-scope
MCP servers with `claude mcp add --scope user`. By default it adds them only to
the default profile (`~/.claude`). The work profile is opt-in and gets Serena
only. Context7 is remote, so it is never added there, and every run removes an
existing user-scope entry. To add Serena to the work profile:

```sh
CLAUDE_TOOL_TARGETS="work" ./scripts/install-claude-tools.sh
```

Serena runs with `--context=claude-code`, which hides Serena tools that
duplicate Claude Code's built-in tools. Other existing entries are left unchanged.
Set `NONO_SKIP_CLAUDE_PACK=1` to skip the nono Claude Code pack. Run Claude
Code in the sandbox with:

```sh
nono run --profile nolabs-ai/claude -- claude
```

The nono installer pins `v0.80.0`. Set `NONO_VERSION` to install a different
release. Replace `v0.80.0` with the tag that you want:

```sh
NONO_VERSION=v0.80.0 ./scripts/install-nono.sh
```

## What each tool does

`nono` runs an agent process inside an OS-level sandbox. It limits filesystem,
network, and credential access. The OpenCode pack adds a plugin and a
`nono-sandbox` skill. The plugin does nothing outside a nono session. On WSL2,
nono reports degraded capability elevation because seccomp notify is not
available. Filesystem and network restrictions still apply.

`serena` is a semantic code MCP server. It uses language servers to find
symbols, references, and definitions. It creates a `.serena/` directory in each
project. This repository ignores that directory.

`context7` is a remote MCP server that returns current library documentation.
Prompts and library queries leave the machine when the agent uses Context7.
The Context7 project is MIT-licensed.

## Context and token cost

The measurement uses a fresh OpenCode process and a fixed prompt. The model is
`opencode/deepseek-v4.1-flash-free`. The command is:

```sh
opencode run --standalone --format json \
  --model opencode/deepseek-v4.1-flash-free \
  --title context-measure-baseline \
  "Reply with exactly: OK"
```

The output contains a session ID. Run `opencode session export <session-id>` to
read the message. The measurement adds `tokens.input` and `tokens.cache.read`.
A generated session title can add a second model call, so the measurement uses
the assistant message. The input and cache split changes with prompt caching.
The sum is stable.

The measurements are from 2026-10-22 on OpenCode 2.1.2.

| Step | Input | Cache read | Total | Delta |
| --- | ---: | ---: | ---: | ---: |
| Baseline | 98 | 8064 | 8162 | 0 |
| Add nono | 6703 | 1536 | 8239 | +77 |
| Add Serena | 47 | 8192 | 8239 | 0 |
| Add Context7 | 47 | 8192 | 8239 | 0 |
| All three | 47 | 8192 | 8239 | +77 |

nono adds 77 tokens to the first request. The nono OpenCode pack adds a plugin
tool and a skill. Set `NONO_SKIP_OPENCODE_PACK=1` when you run
`./scripts/install-nono.sh` to skip the pack. Serena and Context7 expose their
tools through the Code Mode `execute` tool. Their schemas do not enter the
first request, so the first request cost does not change. A tool call adds
tokens when the agent uses it.

A model update, a prompt change, or a new tool version can change these
numbers. Run the same measurement after a change that can affect the tool
catalog.

## Remove

Remove the nono OpenCode pack and binary:

```sh
nono remove nolabs-ai/opencode
rm ~/.local/bin/nono
```

Remove Serena:

```sh
uv tool uninstall serena-agent
```

Remove the Claude Code entries (add `CLAUDE_CONFIG_DIR=~/.claude-work` for the
work profile) and the nono Claude Code pack:

```sh
claude mcp remove --scope user serena
claude mcp remove --scope user context7
nono remove nolabs-ai/claude
```

Remove the `serena` entry from `profiles/opencode-personal/opencode.jsonc`.
Remove the `context7` entry from the same file to disable Context7. Run
`./install.sh personal` again to link the changed profile.

## Limits

nono is Apache-2.0 and pre-1.0. Test it on a scratch repository before you use
it on important work. A sandbox lowers risk. It does not prove that a command
is safe.

Serena is GPL-3.0. Context7 is MIT-licensed. Review the licenses before you
redistribute this setup.

For the profile configuration, see
[Personal OpenCode profile](personal-opencode.md).
