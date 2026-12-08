# BobDaGecko's Dotfiles

This repository acts as the "source of truth" for my personal development environment.

## Philosophy & Architecture

The core philosophy of this project is to build a system that is **OS and environment agnostic** and **highly dynamic**. Whether deploying to a daily-driver Windows or Linux desktop, a WSL instance, or a minimal headless server, this setup allows for the rapid installation of preferred environments or the selective tracking of specific configuration files.

This flexibility is achieved by orchestrating three primary tools:

* **[Chezmoi](https://www.chezmoi.io/):** The core dotfile manager. It applies the configuration files, handles templating, clones third-party shell plugins, and runs automation scripts.
* **[Mise](https://mise.jdx.dev/):** Used for the streamlined, dynamic management of programming languages, SDKs, and CLI tools. It replaces disparate tools like `nvm` or `pyenv` and centralizes environment configuration in `~/.config/mise/config.toml`.
* **[RBW / Bitwarden](https://github.com/doy/rbw):** A stateful, background-agent client for Bitwarden. `rbw-agent` holds a timed vault session **and serves the vault's SSH keys as a native SSH agent**, so `git@github.com` works on every Linux/WSL machine without key files on disk and without bridging to the Windows Bitwarden app.
* **[Bitwarden Secrets Manager](https://bitwarden.com/help/secrets-manager-overview/) (`bws`):** Holds the API keys that programs use. `with-secrets` hands them to one command at a time (see [Secrets](#secrets)).

---

## What's in here

Everything chezmoi manages is in `home/` (`.chezmoiroot` points there), and the paths below are inside it. Files at the top of the repo never reach `$HOME`.

| Source path | Becomes | Notes |
| :--- | :--- | :--- |
| `.chezmoi.toml.tmpl` | `~/.config/chezmoi/chezmoi.toml` | Asks once per machine: git name/email, Bitwarden email, Secrets Manager project ID. Detects WSL (`is_wsl`). |
| `.chezmoiexternal.toml` | `~/.oh-my-zsh`, `~/.config/zsh/custom/{plugins,themes}/*` | oh-my-zsh, Powerlevel10k and the 6 third-party zsh plugins. Cloned on first apply, pulled weekly. |
| `.chezmoiremove` | — | Deletes the pre-Oct-2026 copies under `~/.oh-my-zsh/custom`. |
| `dot_zshrc`, `dot_p10k.zsh` | `~/.zshrc`, `~/.p10k.zsh` | `ZSH_CUSTOM=~/.config/zsh/custom`. |
| `dot_config/zsh/custom/*.zsh` | `~/.config/zsh/custom/` | `aliases.zsh`, `env.zsh` (rbw SSH agent, fzf, editor), `keybindings.zsh`. |
| `dot_config/mise/config.toml` | `~/.config/mise/config.toml` | Global runtimes and CLIs. |
| `dot_config/nvim/` | `~/.config/nvim/` | LazyVim. `markdown-preview.lua` is templated (WSL opens Windows Firefox). |
| `dot_config/git/` | `~/.config/git/{config,ignore}` | Identity + global ignore. |
| `create_empty_dot_gitconfig` | `~/.gitconfig` | Created empty, never overwritten. Catches machine-local `git config --global` writes (e.g. `gh auth setup-git`) so they don't land in the managed XDG file. |
| `dot_config/rbw/create_config.json.tmpl` | `~/.config/rbw/config.json` | Only created if missing. After that, rbw owns it (`rbw config set ...`). |
| `dot_local/bin/executable_with-secrets.tmpl` | `~/.local/bin/with-secrets` | Runs a command with named Secrets Manager keys in its environment. |
| `tests/` | — | `tests/with-secrets.sh` checks the helper against fake `rbw` and `bws`. |
| `run_once_before_05-oh-my-zsh-git-check.sh` | — | Moves a non-git `~/.oh-my-zsh` aside so the external can clone it. |
| `run_onchange_before_10-install-packages.sh.tmpl` | — | apt/pacman/dnf base packages, then `chsh` to zsh. |
| `run_onchange_after_20-mise-install.sh.tmpl` | — | `mise install` whenever `config.toml` changes. |
| `run_onchange_after_30-nvim-lazy-restore.sh.tmpl` | — | `Lazy! restore` whenever `lazy-lock.json` changes. |
| `run_onchange_after_setup-wsl-interop.sh` | — | WSL only: systemd unit that re-registers the `WSLInterop` binfmt handler. |

---

## The Bootstrap Process

Setting up a fresh machine occurs in two automated stages:

1. **Stage 1 (Base Foundations, `bootstrap.sh`):** Detects the distro, installs Git/Curl/Unzip, provisions `mise`, builds `rbw` with Cargo, unlocks the vault (which starts the SSH agent), and checks GitHub SSH auth.
2. **Stage 2 (Chezmoi Orchestration):** `chezmoi init --apply` asks the per-machine questions, installs system packages, lays down the files, clones oh-my-zsh and the plugins, then runs `mise install` and pins the Neovim plugins.

---

## Quick Start (Linux / WSL)

On Debian, Ubuntu, Arch, or Fedora, use the universal bootstrap script. It will detect your package manager and prompt you for installation preferences.

```bash
# One-liner bootstrap
sudo apt update && sudo apt install -y curl || sudo pacman -Syu --noconfirm curl || sudo dnf install -y curl; bash -c "$(curl -fsSL https://raw.githubusercontent.com/bobdagecko/dotfiles/main/bootstrap.sh)"
```

Then open a new terminal (zsh is now the login shell) and run `rbw unlock` once per session when SSH asks for a key.

### Script Flags
You can automate the script behavior by passing flags. If no flags are passed, the script defaults to interactive prompts.

| Flag | Description |
| :--- | :--- |
| `--mise` / `--no-mise` | Explicitly enable or skip `mise` installation. |
| `--rbw` / `--no-rbw` | Explicitly enable or skip `rbw` installation. |
| `--no-prompt` | Run with all defaults (Full setup) without asking. |

**Example: Minimal Server Setup**
Installs only Git and Chezmoi, skipping the language managers and password vaults. The repo is public, so it clones over HTTPS.
```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/bobdagecko/dotfiles/main/bootstrap.sh)" -s -- --no-mise --no-rbw
```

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

* `mise use -g <tool>` edits the live `~/.config/mise/config.toml`. Follow it with `chezmoi re-add ~/.config/mise/config.toml`.
* After `:Lazy update` in Neovim, `chezmoi re-add ~/.config/nvim/lazy-lock.json` so other machines pin the same versions.
* Adding a third-party zsh plugin means editing **both** `plugins=()` in `dot_zshrc` and `.chezmoiexternal.toml`.
* `rbw` must be unlocked (`rbw unlock`) before `git push`/`ssh` will find a key.
* Machine without rbw yet? Install it first (see `bootstrap.sh` step 3) or pull over HTTPS: `chezmoi git -- remote set-url origin https://github.com/bobdagecko/dotfiles.git`.

---

## Secrets

| Where | What goes there | Read by |
| :--- | :--- | :--- |
| **Personal vault** (`rbw`) | Logins, SSH keys, recovery codes, the [Launchpad profile](#launchpad-profile), and the one token that opens Secrets Manager (`bws-pcs`). | Me, and the SSH agent. |
| **Secrets Manager** (`bws`) | API keys, tokens and webhooks that programs use. | Programs, through `with-secrets`. |

No key or token is loaded by `.zshrc` or written to a file by chezmoi. chezmoi's `bitwardenSecrets` template function is not used for API keys because it would put them on disk in plain text.

**Projects** are split by where a key is used, not by app, because the free plan has 3 projects and 3 machine accounts: `dev` for PCs (machine account `pcs`, read-only) and `servers` for servers. A key used in both places is stored in both.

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

When `with-secrets` says the token has expired:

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

The version is pinned in `dot_config/mise/config.toml`. mise checks the download against the SHA-256 that GitHub records for the release file. Bitwarden also publishes `bws-sha256-checksums-<version>.txt` next to it.

---

## Windows 11

Chezmoi is **not** applied on the Windows side yet (`.chezmoiignore` keeps zsh files out of `C:\Users` if it ever is). For Git on the Windows host itself, the Bitwarden Desktop app's SSH agent is used:

1. `winget install --id Bitwarden.Bitwarden -e --source winget`
2. **Services** → **OpenSSH Authentication Agent** → Startup type `Disabled` (the Bitwarden agent takes over the same pipe).
3. Bitwarden Desktop → **Settings** → enable **SSH agent**.

WSL does **not** use this agent. It runs its own `rbw-agent` (see above), so no npiperelay/socat bridge is needed.

---

## Post-Install Verification

```bash
chezmoi status             # should print nothing
chezmoi doctor             # chezmoi's own health check
rbw unlocked && ssh-add -l # vault unlocked, keys visible
ssh -T git@github.com      # "Hi BobDaGecko! ..."
mise ls --missing          # should print nothing
```
