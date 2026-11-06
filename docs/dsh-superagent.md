# DSH superagent

`dsh-superagent` is a proactive coding agent for one GitHub repository, packaged
as a DeepSeek Harness bundle. It listens to GitHub and, optionally, Feishu. When
an allowed person asks for work, it opens a work item, works in its own DSH
session, and answers in the original conversation. A web panel shows what needs
a person.

It is part of the personal context. It is separate from the OpenCode profile and
from the work Claude profile.

| Item | Value |
| --- | --- |
| Harness | DeepSeek Harness (`dsh`) |
| Profile | `superagent` under `$DSH_HOME` (default `~/.dsh`) |
| Panel | `http://127.0.0.1:3082` |
| Bundle checkout | `~/projects/dsh-superagent-prototype` |
| State | `~/.dsh/state/superagent` |
| Launcher | `dsh-superagent` (start, stop, restart, status) |

The bundle is a research prototype from DeepSeek, not a production product.
Review it before you point it at a repository that matters.

## Install

Prerequisites: Node.js 22.19+ or 24+, pnpm 11, git 2.32+, tmux, Python 3.8+,
GitHub CLI 2.48+, and `dsh` 0.2.1. The installer does not install them.

```sh
npm install -g @deepseek-ai/dsh@0.2.1-rc.3
./install.sh dsh
```

The installer:

1. Clones `https://github.com/deepseek-ai/dsh-superagent-prototype` to
   `~/projects/dsh-superagent-prototype` if it is not there.
2. Runs `pnpm install` and `pnpm build` in the checkout.
3. Creates the `superagent` profile from DSH's web template if it does not exist.
4. Adds the bundle to the profile as a `link:` dependency.
5. Renders `profiles/dsh-superagent/cordis.patch.yml` into
   `$DSH_HOME/profiles/superagent/cordis.patch.yml` when the profile has no
   `dsh-superagent` entry yet. A profile from the web template starts with an
   empty patch, so that empty file is replaced and backed up.
6. Installs the `dsh-superagent` launcher in `~/.local/bin`.

Overrides:

| Variable | Default |
| --- | --- |
| `DSH_HOME` | `~/.dsh` |
| `DSH_SUPERAGENT_PROFILE` | `superagent` |
| `DSH_SUPERAGENT_ROOT` | `~/projects/dsh-superagent-prototype` |
| `DSH_SUPERAGENT_REPO` | `https://github.com/deepseek-ai/dsh-superagent-prototype.git` |
| `DSH_SUPERAGENT_URL` | `http://127.0.0.1:3082` |

The machine config is rendered, not linked. `stateDir` must be an absolute
path, so the file belongs to the machine, not to this repo. If the file already
configures `dsh-superagent`, the installer leaves it alone. Merge changes by
hand.

## Start, stop, status

```sh
dsh-superagent start
dsh-superagent status
dsh-superagent stop
dsh-superagent restart
```

The launcher calls the bundle's own `scripts/dsh-superagent`, which runs
`dsh --profile superagent` in the tmux session `dsh-superagent`.

`status` exit codes:

| Code | Meaning |
| --- | --- |
| 0 | Running normally |
| 1 | Not running, duplicated, unreachable, or the runtime reports an error; a restart may fix it |
| 2 | Running, but a Source or policy sync reports an error; a restart does not fix it |
| 3 | Running and waiting for setup |

Open the URL printed by `start`, then choose **Superagent** in the sidebar.

## First-time setup

The bundle has its own guided setup. Read `SETUP.md` in the checkout and let an
agent follow it with you. The steps that need your hands are:

1. Create a GitHub account for the agent and give it write access to the
   repository. Do not use your own account.
2. Create a `gh-agent` wrapper and sign it in as that account:

   ```sh
   mkdir -p ~/.local/bin
   cat > ~/.local/bin/gh-agent <<'EOF'
   #!/bin/sh
   GH_CONFIG_DIR="$HOME/.config/gh-agent" exec gh "$@"
   EOF
   chmod +x ~/.local/bin/gh-agent
   gh-agent auth login
   gh-agent api user --jq .login
   ```

3. In the panel, set the GitHub repository and the `gh-agent` CLI under
   **Sources**, the allowed logins under **Policy**, and the checkout root and
   prepare command under **Execution**.

DSH also needs a model provider. Configure it in the DSH profile you use
normally. The superagent profile uses that default model unless its Eval or
Execution settings name another.

## Verify

```sh
dsh --version
dsh-superagent status
curl -s -H 'x-orchestrator-request: 1' http://127.0.0.1:3082/orchestrator/api/state
```

`status` exits 0 when the service runs and setup is complete.

## Update

```sh
./install.sh dsh --update   # git pull --ff-only, rebuild, reinstall
dsh-superagent restart
```

Back up `~/.dsh/state/superagent` before an upgrade. It holds the database,
ticket directories, worker shims, and the agent's git configuration.

## Remove

```sh
dsh-superagent stop
rm -f ~/.local/bin/dsh-superagent
rm -rf ~/.dsh/profiles/superagent
```

Delete `~/.dsh/state/superagent` and the checkout only when you no longer need
the data. Backups from installation are under
`~/.local/state/development-setup/backups/`.

## Security

- Workers run with `danger-full-access` as your OS user. They can read your
  home directory. Use a dedicated OS account for real isolation.
- The agent acts as its own GitHub account through `gh-agent`, never as you.
- The panel listens on `127.0.0.1` only. The management API requires the
  `x-orchestrator-request: 1` header and a local Host.
- Feishu is optional. It needs a bot app and a separate `lark-cli` config.
