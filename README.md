# BobDaGecko's Dotfiles

This repository acts as the "source of truth" for my personal development environment.

## Philosophy & Architecture

The core philosophy of this project is to build a system that is **OS and environment agnostic** and **highly dynamic**. Whether deploying to a daily-driver Windows or Linux desktop, a WSL instance, or a minimal headless server, this setup allows for the rapid installation of preferred environments or the selective tracking of specific configuration files.

This flexibility is achieved by orchestrating three primary tools:

* **[Chezmoi](https://www.chezmoi.io/):** The core dotfile manager. It applies the configuration files, handles templating, downloads the zsh plugins at fixed commits, and runs automation scripts.
* **[Mise](https://mise.jdx.dev/):** Used for the streamlined, dynamic management of programming languages, SDKs, and CLI tools. It replaces disparate tools like `nvm` or `pyenv` and keeps the tool list in `~/.config/mise/`, with exact versions and checksums in `mise.lock`.
* **[RBW / Bitwarden](https://github.com/doy/rbw):** A stateful, background-agent client for Bitwarden. `rbw-agent` holds a timed vault session **and serves the vault's SSH keys as a native SSH agent**, so `git@github.com` works on every Linux/WSL machine without key files on disk and without bridging to the Windows Bitwarden app.
* **[Bitwarden Secrets Manager](https://bitwarden.com/help/secrets-manager-overview/) (`bws`):** Holds the API keys that programs use. `with-secrets` hands them to one command at a time (see [Secrets](#secrets)).

---

## What's in here

Everything chezmoi manages is in `home/` (`.chezmoiroot` points there), and the paths below are inside it. Files at the top of the repo never reach `$HOME`.

| Source path | Becomes | Notes |
| :--- | :--- | :--- |
| `.chezmoi.toml.tmpl` | `~/.config/chezmoi/chezmoi.toml` | Asks once per machine: server or PC, then on a PC git name/email, Bitwarden email and Secrets Manager project ID, on a server the name to show and whether to install `with-secrets`. Detects WSL (`is_wsl`). |
| `.chezmoidata.toml` | — | Defaults for machines that haven't been asked yet. |
| `.chezmoiignore` | — | Which files only a PC or only a server gets. |
| `.chezmoiexternal.toml` | `~/.oh-my-zsh`, `~/.config/zsh/custom/{plugins,themes}/*` | oh-my-zsh, Powerlevel10k and the 6 third-party zsh plugins, each at a fixed commit. |
| `dot_zshrc`, `dot_p10k.zsh` | `~/.zshrc`, `~/.p10k.zsh` | `ZSH_CUSTOM=~/.config/zsh/custom`. Agent shells (non-interactive, or `CLAUDECODE` set) get no aliases and no zoxide `cd`. |
| `dot_config/zsh/custom/*.zsh` | `~/.config/zsh/custom/` | `aliases.zsh` (your shells only: tmux `t`/`ta`/`tl`/`tk`/`tf`, sesh `s`, Claude `cs`/`clc`/`clr`, WSL `winopen`/`reveal`), `env.zsh` (rbw SSH agent, fzf, editor), `keybindings.zsh` (Esc Esc = sudo, Shift+Enter from Windows Terminal = Enter). Every line has a note that `dots` shows. |
| `dot_config/tmux/tmux.conf.tmpl` | `~/.config/tmux/tmux.conf` | tmux from the distro (3.5a on Debian 13). Prefix Ctrl+Space on a PC, Ctrl+B on a server (dark red, `SERVER` badge), so the two nest. `prefix ?` lists every key, `prefix /` opens `dots`. |
| `dot_local/bin/executable_claude-session` | `~/.local/bin/claude-session` | `cs NAME`: opens or creates the tmux session `cl-NAME` running `claude --continue --remote-control` in a folder, one Claude per folder. See [tmux and Claude](#tmux-and-claude). |
| `dot_local/bin/executable_dots` | `~/.local/bin/dots` | What you have and how to use it: `dots` (searchable list of aliases, keys and tools), `dots tools`, `dots doctor`. |
| `private_dot_claude/skills/dotfiles/SKILL.md` | `~/.claude/skills/dotfiles/` | Lets Claude answer "how do I … with my dotfiles" from this repo. The only thing managed inside `~/.claude`. |
| `dot_config/mise/conf.d/00-common.toml` | `~/.config/mise/conf.d/` | Tools for every machine. |
| `dot_config/mise/config.toml` | `~/.config/mise/config.toml` | Tools for PCs only: languages and CLIs. |
| `dot_config/mise/mise.lock` | `~/.config/mise/` | The exact version and checksum of every tool. |
| `dot_config/nvim/` | `~/.config/nvim/` | LazyVim. Ctrl+H/J/K/L move across Neovim splits and tmux panes (`smart-splits.lua`). On WSL, `gx` opens files and links in Windows (`lua/config/wsl.lua`). `markdown-preview.lua` is templated (WSL opens Windows Firefox). |
| `dot_local/bin/executable_nvim-win` | `~/.local/bin/nvim-win` | PC: opens a Windows path in Neovim, for the Explorer menu entry in `windows/`. |
| `dot_config/git/` | `~/.config/git/{config,ignore}` | Identity, global ignore, and delta as the pager (less, then cat, until mise has installed delta). |
| `create_empty_dot_gitconfig` | `~/.gitconfig` | Created empty, never overwritten. Catches machine-local `git config --global` writes (e.g. `gh auth setup-git`) so they don't land in the managed XDG file. |
| `dot_config/rbw/create_config.json.tmpl` | `~/.config/rbw/config.json` | Only created if missing. After that, rbw owns it (`rbw config set ...`). |
| `dot_local/bin/executable_with-secrets.tmpl` | `~/.local/bin/with-secrets` | Runs a command with named Secrets Manager keys in its environment. On a server: `/usr/local/bin/with-secrets`. |
| `run_onchange_before_10-install-packages.sh.tmpl` | — | PC: apt/pacman/dnf base packages (tmux among them), then `chsh` to zsh. |
| `run_onchange_before_10-install-server-packages.sh.tmpl` | — | Server: the few Debian packages it needs, if missing. tmux too, but where sudo isn't available it warns and carries on without it. |
| `run_onchange_after_20-mise-install.sh.tmpl` | — | `mise install --locked` whenever the tools or the lock change. |
| `run_onchange_after_30-nvim-lazy-restore.sh.tmpl` | — | `Lazy! restore` whenever `lazy-lock.json` changes. |
| `run_onchange_after_setup-wsl-interop.sh` | — | WSL only: systemd unit that re-registers the `WSLInterop` binfmt handler. |
| `run_onchange_after_40-install-server-secrets.sh.tmpl` | — | Server, if chosen: `bws` and `with-secrets` for root. |

---

At the top of the repo: `bootstrap.sh` sets up a machine, `scripts/update-zsh.sh` moves the pinned zsh code, and `tests/ci.sh` sets up a server and a PC from zero on GitHub after every push. Each feature's checks are in `tests/checks/`; `tests/local-checks.sh pc|server` runs them on a PC without root, in a throwaway home made by `tests/sandbox.sh`. `windows/` holds the Windows side, which chezmoi doesn't apply: scripts you run there and settings to check, and `docs/USAGE.md` is the guide to using all of it.

---

## Setting up a PC (Linux / WSL)

For Debian, Ubuntu, Arch or Fedora on 64-bit Intel/AMD:

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/bobdagecko/dotfiles/main/bootstrap.sh)"
```

1. Installs git and curl if needed, then chezmoi and mise at fixed versions with checked downloads.
2. Clones this repo, asks the per-machine questions, and saves every file it is about to replace to `~/dotfiles-backup-DATE.tar.gz`.
3. `chezmoi apply`: system packages, files, zsh code, tools, Neovim plugins.
4. Builds `rbw`, unlocks the vault and switches the repo to SSH if GitHub accepts the key.

If a step fails, fix the cause and run the same command again. Then open a new terminal, and run `rbw unlock` once per session when SSH asks for a key.

| Option | |
| :--- | :--- |
| `--preview` | Show what would change, and change nothing. |
| `--no-rbw` | Skip step 4. |
| `--ref REF` | Use this commit or branch instead of `main`. |
| `--server`, `--name`, `--secrets` | See below. |

Options go after the word `bootstrap`, which `bash -c` needs as a name: `bash -c "$(curl ...)" bootstrap --preview`.

---

## Setting up a server

For a headless Debian 13 server on 64-bit Intel/AMD, as a normal user who can use sudo. It gets the shell, the git config, Neovim as an editor for config files, and the tools in [`00-common.toml`](home/dot_config/mise/conf.d/00-common.toml). It gets no vault, SSH keys, GitHub sign-in, compilers or languages.

Nothing updates by itself. A sudo password gets typed into this shell, so every piece of code it loads has a fixed version, and `COMMIT` is one you have read:

```bash
COMMIT=...   # the full commit hash
```

```bash
bash -c "$(curl -fsSL "https://raw.githubusercontent.com/bobdagecko/dotfiles/$COMMIT/bootstrap.sh")" bootstrap --server --secrets --ref "$COMMIT" --name NAME --preview
```

Run it again without `--preview` to do it. The commit is in there twice: once for the script, once for the dotfiles it installs.

| Option | |
| :--- | :--- |
| `--name NAME` | What the prompt and the terminal title show instead of the hostname. Asked if missing. Stored only on the server. |
| `--secrets` | Also install `bws` and `with-secrets` for root. Leave it out if no program there needs a key. |

**sudo** is used for two things: installing those of `ca-certificates curl git tmux unzip zsh` (and `python3` with `--secrets`) that are missing, and with `--secrets` copying `bws` and `with-secrets` to `/usr/local/bin`.

**The login shell** stays as it is. Try `zsh -l` first. If it works, run `chsh -s /usr/bin/zsh`, and keep the session open until a second login has worked. If zsh is the login shell already, the new setup is live at the next login, so keep the session open from the start.

**If the server is already in use:**

* `~/.zshrc` gets replaced. Put your own settings for this machine (`PATH`, aliases, functions) in `~/.config/zsh/custom/local.zsh` before the setup. It loads after the aliases in this repo, so yours win, and chezmoi leaves it alone. Aliases reach only your own shells: Claude Code's agent shells get none, including yours from `local.zsh`. Functions there do reach agents, so guard any that replace a command with `[[ -o interactive && -z $CLAUDECODE ]] || return`.
* A `~/.tmux.conf` from before still loads, ahead of this repo's `~/.config/tmux/tmux.conf`. Move it aside once anything you still want from it is in a PR to this repo.
* Aliases like `dcup` and `dcdown` work on the compose file in the current folder. Check that yours didn't mean another one.
* An existing chezmoi or mise is kept, also when you go back to an older commit. mise is updated only if it's too old for the lock file.
* Tools in an existing `~/.config/mise/config.toml` stay, but each must be in this repo's `mise.lock`, or the setup stops and names it.

### Keys for programs on a server

The server has its own Secrets Manager token, which can only read the `servers` project. Only root can read the token, so a program that runs as you, including Claude Code, needs your sudo password to use it. **That protection is gone if your user can become root in another way**, such as membership of the `docker` group (a container can read every file on the server) or sudo without a password. Then treat every key in `servers` as readable by anything that runs as you.

Set it up once:

1. Secrets Manager → **Machine accounts** → `servers`, with **Can read** on the project `servers` and nothing else. Create one **access token per server**, named after it, so each can be revoked alone.
2. On the server, `sudo with-secrets --setup` asks for the project ID and the token, checks them with Bitwarden, and stores the token encrypted in `/etc/credstore.encrypted`. If your Bitwarden account isn't in the US region, set the region in root's `~/.config/bws/config` first.

Then use it like on a PC, with sudo in front. The command itself runs as you, with only the keys you named:

```bash
sudo with-secrets CURSEFORGE_API_KEY -- ./publish.sh
```

A systemd service, which drops from root to the user `bot` before the program starts. It fetches the keys at each start, so after changing one, restart the service:

```ini
[Unit]
Wants=network-online.target
After=network-online.target

[Service]
ExecStart=/usr/local/bin/with-secrets --user bot DISCORD_TOKEN -- /opt/bot/run
Restart=on-failure
RestartSec=30
```

Docker Compose, with `environment: [DISCORD_TOKEN]` in the compose file. Docker keeps the value in the container's settings, which anyone who may use Docker can read:

```bash
sudo with-secrets --user root DISCORD_TOKEN -- docker compose up -d
```

To add `with-secrets` later, run the setup command again with `--secrets`. To replace a token, run `sudo with-secrets --setup` again. To remove everything, revoke the token in Secrets Manager, then:

```bash
sudo rm /etc/credstore.encrypted/bws-token /etc/with-secrets.json /usr/local/bin/bws /usr/local/bin/with-secrets
```

### Updating a server

Read what changed since the server's commit, which `chezmoi git -- log -1` shows:

```bash
chezmoi git -- fetch origin
```

```bash
chezmoi git -- diff HEAD origin/main
```

Then run the setup command again with the new `COMMIT`, first with `--preview`. `--name` and `--secrets` are remembered. Files it replaces are saved first, as before. To go back, run it with the previous commit: files, zsh code, tools and Neovim plugins all return to their old versions.

`chezmoi update` refuses to run on a server, so it can't follow `main` by accident. Don't run `mise use -g` or `mise upgrade` there either: change the tools on a PC and commit.

### Removing it from a server

1. If zsh is the login shell: `chsh -s /bin/bash`, and check that a new login works.
2. Copy `~/.config/zsh/custom/local.zsh` somewhere else if you made one. Then delete `~/.zshrc`, `~/.p10k.zsh`, `~/.config/git/{config,ignore}`, `~/.oh-my-zsh` and `~/.config/zsh`. Leave `~/.gitconfig`: the setup never changes one that exists, so it isn't in the backup.
3. Delete `~/.local/share/{chezmoi,mise,nvim}`, `~/.local/state/{mise,nvim}`, `~/.config/{chezmoi,mise,nvim}`, `~/.cache/{chezmoi,mise,nvim,oh-my-zsh,gitstatus}`, `~/.cache/p10k-*` and `~/.local/bin/{chezmoi,mise}`.
4. Last, `tar -xzf ~/dotfiles-backup-DATE.tar.gz -C ~` puts your old files back. Use the oldest backup if there are several.
5. If it was set up with `--secrets`, remove that too (see [above](#keys-for-programs-on-a-server)).

---

## Day-to-day

```bash
chezmoi update             # git pull + apply (what you run on the "other" machine)
chezmoi update --init      # same, but re-reads .chezmoi.toml.tmpl first (needed when it gained new questions)
chezmoi diff               # preview before applying
chezmoi edit --apply ~/.zshrc
chezmoi re-add             # pull edits made directly in $HOME back into the repo
chezmoi cd                 # drop into the repo to commit/push
```

Gotchas:

* New tools are pinned to an exact version. To move one, change it in `conf.d/00-common.toml` or `config.toml` and run `mise lock -g TOOL`; `mise upgrade` only moves the `latest` entries.
* `mise use -g <tool>` and `mise upgrade` change the live files in `~/.config/mise`. Follow them with `chezmoi re-add ~/.config/mise` and, if an npm tool was added, `chezmoi add ~/.config/mise/locks`. A tool that servers should have too goes in `conf.d/00-common.toml`.
* The tools stay at the versions in `mise.lock` until someone runs `mise upgrade`. The zsh code stays at its commits until someone runs `scripts/update-zsh.sh`, which prints a link to each change.
* zsh says `Insecure completion-dependent directories detected`: a folder in its search path belongs to another user, often one that doesn't exist here because an installer unpacked a tarball as root and kept the owner from the build machine. Find it with `zsh -c 'autoload -U compaudit; compaudit'` and give it to root (`sudo chown root:root DIR`, `-R` for that program's own folders). Don't set `ZSH_DISABLE_COMPFIX`: then zsh loads code from a folder someone else can write to.
* If `chezmoi` says that a file in `~/.oh-my-zsh` or `~/.config/zsh/custom/{plugins,themes}` has changed, choose `overwrite`. It asks that when an update brings back a file that an earlier one had deleted.
* After `:Lazy update` in Neovim, `chezmoi re-add ~/.config/nvim/lazy-lock.json` so other machines pin the same versions.
* Adding a third-party zsh plugin means editing **both** `plugins=()` in `dot_zshrc` and `.chezmoiexternal.toml`. A plugin for a tool also goes in the list below `plugins=()`, so machines without the tool skip it.
* `rbw` must be unlocked (`rbw unlock`) before `git push`/`ssh` will find a key.
* Machine without rbw yet? Run `bootstrap.sh` again without `--no-rbw`, or pull over HTTPS: `chezmoi git -- remote set-url origin https://github.com/bobdagecko/dotfiles.git`.

Not sure what's there? `dots` lists every alias, key and tool with a note, `dots doctor` checks this machine, and [docs/USAGE.md](docs/USAGE.md) walks through a day with tmux, Claude and Neovim. Claude sessions can answer from the repo too (the `dotfiles` skill).

---

## tmux and Claude

`cs NAME` (in the folder you want) starts Claude in the tmux session `cl-NAME`, with Remote Control on, or attaches to it if it's already running. Inside tmux, prefix `C` does the same. Claude keeps running when SSH drops or you switch devices: run `cs NAME` again from any machine, or carry on through Remote Control. After a reboot, `cs NAME` continues the last conversation in that folder. Only one Claude runs per folder, because two would write to the same conversation. `CLAUDE_SESSION_RC=0 cs NAME` leaves Remote Control off.

Settings that live in each machine's `~/.claude/settings.json` (set them with `/config`; this repo doesn't manage that file, because Claude writes to it too):

* `cleanupPeriodDays`: transcripts older than this (default 30) are deleted, and `--continue` can't find them. On a server, set it to 365 or so.
* `preferredNotifChannel: "terminal_bell"`: a waiting Claude rings the bell, which tmux shows in the window list and Windows Terminal turns into a sound and taskbar flash (`windows/terminal.md`).
* Phone notifications: `/config` → push when actions are required (needs Remote Control).

`dots doctor` warns about the first two.

---

## Secrets

| Where | What goes there | Read by |
| :--- | :--- | :--- |
| **Personal vault** (`rbw`) | Logins, SSH keys, recovery codes, the [Launchpad profile](#launchpad-profile), and the one token that opens Secrets Manager (`bws-pcs`). | Me, and the SSH agent. |
| **Secrets Manager** (`bws`) | API keys, tokens and webhooks that programs use. | Programs, through `with-secrets`. Servers: see [Keys for programs on a server](#keys-for-programs-on-a-server). |

No key or token is loaded by `.zshrc` or written to a file by chezmoi. chezmoi's `bitwardenSecrets` template function is not used for API keys because it would put them on disk in plain text.

**Projects** are split by where a key is used, not by app, because the free plan has 3 projects and 3 machine accounts: `dev` for PCs (machine account `pcs`, read-only) and `servers` for servers (machine account `servers`, read-only). A key used in both places is stored in both.

**Names** look like environment variables. Shared keys use the service name (`CURSEFORGE_API_KEY`, `MODRINTH_TOKEN`). Keys for one project start with its name (`SGCP_DISCORD_WEBHOOK`). A name may exist only once per project.

### Using a key

```bash
with-secrets CURSEFORGE_API_KEY -- ./publish.sh "My Pack"
with-secrets CURSEFORGE_API_KEY MODRINTH_TOKEN -- python tools/upload.py
```

Only the keys you name are added to the environment the command would have had anyway, and never the token itself. It needs an unlocked vault (`rbw unlock`). Don't put a key in a command's arguments, where other processes can see it. For `curl`, pass the header on stdin:

```bash
with-secrets CURSEFORGE_API_KEY -- sh -c 'printf "x-api-key: %s" "$CURSEFORGE_API_KEY" | curl -H @- https://api.curseforge.com/v1/games'
```

`with-secrets` exits with the command's own status, or 125 when it failed before running the command.

### Setting up a PC

1. `chezmoi update --init` asks for the `dev` project ID. Find it in Secrets Manager under **Machine accounts** → `pcs` → **Config**.
2. `rbw unlock && rbw sync`
3. `with-secrets CURSEFORGE_API_KEY -- sh -c 'test -n "$CURSEFORGE_API_KEY" && echo ok'`

Skipped the question? `chezmoi init --prompt` asks all of them again.

### Replacing the token

On a server, create a new access token and run `sudo with-secrets --setup` again. On the PCs, when `with-secrets` says the token has expired:

1. Secrets Manager → **Machine accounts** → `pcs` → **Access tokens** → **Create access token**, with an expiry date.
2. In the vault, replace the password of the `bws-pcs` entry with the new token and update the expiry date in its notes.
3. On each PC: `rbw sync`, then run the check above.
4. Revoke the old token if it hasn't expired yet. A PC that already signed in can keep reading for up to an hour.

### Launchpad profile

`~/.config/launchpad/profile.md` is personal, so it lives in the notes of the vault entry `launchpad-profile` and not in this repo. It is stored compressed because a Bitwarden note holds only about 7,400 bytes of plain text, and because `rbw` drops note lines that start with `#`. Nothing syncs it: save it after each change, and restore it on the other PC.

Save. This replaces the vault entry, and `rbw remove` deletes for good, so it first checks that the file is there, that it fits in a note, and that the vault can be read. Run the check below right after it:

```bash
(
  packed=$(gzip -9nc ~/.config/launchpad/profile.md | base64 -w0)
  if [ ${#packed} -lt 100 ] || [ ${#packed} -gt 7439 ]; then echo "not saved: packed size is ${#packed}"; exit 1; fi
  names=$(rbw list) || exit 1
  if printf '%s\n' "$names" | grep -qx launchpad-profile; then rbw remove launchpad-profile || exit 1; fi
  printf '%s\n' "profile is in the notes" "$packed" | rbw add launchpad-profile
)
```

**Don't use `rbw edit` on an entry that a Bitwarden app created or saved.** rbw 1.15.0 can make it unreadable, and then `rbw list` and `rbw get` fail for every entry until that one is deleted ([doy/rbw#364](https://github.com/doy/rbw/issues/364)).

Check that the vault copy is the same as the file. It prints `same`:

```bash
rbw get --field notes launchpad-profile | base64 -d | gunzip | cmp - ~/.config/launchpad/profile.md && echo same
```

Restore on another PC, after `rbw unlock && rbw sync`. A locked vault leaves the existing file alone:

```bash
(umask 077; cd ~ && mkdir -p .config/launchpad && rbw get --field notes launchpad-profile | base64 -d | gunzip > .config/launchpad/profile.new && mv .config/launchpad/profile.new .config/launchpad/profile.md)
```

### Updating `bws`

The version is pinned in `dot_config/mise/config.toml`, and its checksum in `mise.lock`. Servers install the same file from that entry. To update, run `mise use -g bitwarden-secrets-manager@VERSION` on a PC, compare the new checksum in `mise.lock` with Bitwarden's own `bws-sha256-checksums-VERSION.txt` next to the release, and commit.

---

## Windows 11

Chezmoi is **not** applied on the Windows side yet (`.chezmoiignore` keeps zsh files out of `C:\Users` if it ever is). For Git on the Windows host itself, the Bitwarden Desktop app's SSH agent is used:

1. `winget install --id Bitwarden.Bitwarden -e --source winget`
2. **Services** → **OpenSSH Authentication Agent** → Startup type `Disabled` (the Bitwarden agent takes over the same pipe).
3. Bitwarden Desktop → **Settings** → enable **SSH agent**.

WSL does **not** use this agent. It runs its own `rbw-agent` (see above), so no npiperelay/socat bridge is needed.

The terminal is Windows Terminal. `windows/shells.ps1` gives PowerShell 7, cmd and every Windows Terminal profile the same look as zsh (Dracula, MesloLGS NF, and `.p10k.zsh` as the Oh My Posh theme `windows/p10k-rainbow.omp.json`), and sets Shift+Enter inside tmux and the bell; run it with `-WhatIf` first. [`windows/terminal.md`](windows/terminal.md) has the reasons for each setting, how to look at files from Explorer (PowerToys Peek, VS Code), and why WezTerm was dropped. `windows/explorer-menu.ps1` adds "Edit in Neovim (WSL)" to Explorer's right-click menu; run it with `-WhatIf` first, and `-Remove` takes it away.

---

## Post-Install Verification

```bash
chezmoi status             # should print nothing
chezmoi doctor             # chezmoi's own health check
rbw unlocked && ssh-add -l # vault unlocked, keys visible
ssh -T git@github.com      # "Hi BobDaGecko! ..."
mise ls --missing          # should print nothing
dots doctor                # this machine's checks, each with a fix
```
