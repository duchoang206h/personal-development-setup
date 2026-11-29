# Personal OpenCode profile

## Install

```sh
./install.sh personal
./install.sh skills
```

The optional agent tools are separate:

```sh
./install.sh tools
```

`install.sh personal` links the config, global instructions, agents, commands,
and the vendored `stow` skill into `~/.config/opencode`. It also installs the
`opencode-personal` launcher.

`install.sh skills` installs:

- pstack, all skills, globally for OpenCode via the `skills` CLI.
- firstmate's standalone `stow` skill globally for OpenCode.
- The Simple English writing skill globally for OpenCode.

pstack lands in `~/.agents/skills`, which OpenCode discovers automatically.
The repo also links `shared/skills` to `~/.config/opencode/dev-setup-skills` and
declares that path in `opencode.jsonc`, so `stow` is available even if the global
install is removed.

## What is configured

### `opencode.jsonc`

- Superpowers pinned to `v7.0.0` as an OpenCode plugin.
- Local skills path for repo-managed skills.
- Serena local MCP server for semantic code navigation.
- Context7 remote MCP server for current library documentation.
- See [Agent tools](agent-tools.md) for context cost and removal.
- Conservative permission rules:
  - ask before reading `.env` files
  - deny `sudo`
  - deny force-push
  - deny catastrophic `rm -rf /` and `rm -rf ~`. These match exact text, so
    `rm -rf ~/` or `rm -rf "$HOME"` gets past them. They are only a backstop;
    nono is the real safety layer.
- Update checks notify instead of auto-installing.

No default model is set. Pick one with `/model` so the config stays portable
across providers and subscriptions.

### `AGENTS.md`

Global personal instructions: pstack for non-trivial work, Superpowers for
planning/TDD, real verification, small changes, and no secrets in git.

### Agents

- `reviewer` — read-only review subagent. It cannot edit files or spawn more
  subagents.

### Commands

| Command | Purpose |
| --- | --- |
| `/plan <task>` | Read-only planning pass using the built-in `plan` agent |
| `/review` | Review the current diff with the `reviewer` subagent |
| `/ship` | Run verification, fix failures, create local commits, no push |
| `/handoff` | Write a compact next-session handoff |
| `/poteto <task>` | Load pstack's `poteto-mode` skill explicitly |
| `/update-skills` | Update pstack, stow, and simple-english, then run the doctor |

## Optional agent tools

### nono

`nono` is an OS-level sandbox for agent processes. It limits filesystem,
network, and credential access and keeps an audit trail. The OpenCode pack
adds a plugin and a `nono-sandbox` skill; the plugin is inert outside a nono
session.

Install the binary and the OpenCode pack:

```sh
./scripts/install-nono.sh
```

Run OpenCode inside the sandbox:

```sh
nono run --profile nolabs-ai/opencode -- opencode --standalone
```

The `--standalone` flag keeps the OpenCode server and client inside the same
sandbox. Without it, OpenCode can connect to a background server outside the
sandbox.

On WSL2, nono reports degraded capability elevation because seccomp notify is
unavailable. Filesystem and network restrictions still apply. nono is
Apache-2.0 and currently pre-1.0; test it on a scratch repository first.

Remove the package with `nono remove nolabs-ai/opencode`. Remove the binary by
deleting `~/.local/bin/nono`.

### Serena

`serena` is a semantic code MCP server. It uses language servers to expose
symbol search, references, renames, and structured edits instead of line-based
search and replace.

Install it with `uv`:

```sh
./scripts/install-serena.sh
```

The personal OpenCode config starts it with:

```jsonc
"mcp": {
  "servers": {
    "serena": {
      "type": "local",
      "command": ["serena", "start-mcp-server", "--context=ide", "--project-from-cwd"]
    }
  }
}
```

`--context=ide` reduces overlap with OpenCode's built-in tools, and
`--project-from-cwd` activates the repository that OpenCode opened. Serena 2.1
defaults to the REPL interface, which exposes two MCP tools. Switching to one
tool per operation exposes many more tools and costs more context.

Serena creates a local `.serena/` directory in each project. This repository
ignores it. Serena is GPL-3.0.

### Context7

`context7` is a remote MCP server that retrieves current library
documentation. It needs no local install.

The personal OpenCode config adds it with:

```jsonc
"mcp": {
  "servers": {
    "context7": {
      "type": "remote",
      "url": "https://mcp.context7.com/mcp"
    }
  }
}
```

Add `use context7` to a prompt when you want the agent to consult it. A free
Context7 account raises the rate limit. Set `CONTEXT7_API_KEY` in the
environment and add an `Authorization: Bearer <key>` header only if you need
that higher limit.

Context7 is a remote service, so prompts and library queries leave the
machine. It is MIT-licensed. Remove the `context7` entry from the config to
disable it.

## Verify

```sh
./doctor.sh
opencode mcp list
opencode
```

`opencode mcp list` shows `serena connected` and `context7 connected` when the
optional tools are installed and the network is available.

Inside OpenCode, ask it to list skills. You should see pstack skills, Superpowers
skills after the plugin installs, `stow`, and `simple-english`.

## Update

```sh
./install.sh skills
./install.sh tools
```

Superpowers is pinned. To move to a newer release, edit the `plugins` entry in
`profiles/opencode-personal/opencode.jsonc`, then restart OpenCode.

## Remove

Stop OpenCode, then remove the symlinks in `~/.config/opencode` and the
`opencode-personal` launcher. Backups from installation are under
`~/.local/state/development-setup/backups/`. pstack is global; remove it with
`npx skills remove -g`. Superpowers is installed by OpenCode's plugin manager;
remove the entry from `opencode.jsonc` and restart.

For optional tool removal, see [Agent tools](agent-tools.md).
