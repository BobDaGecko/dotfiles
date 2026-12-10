# tmux, terminal tools and persistent Claude sessions: research and proposal

Draft, 2026-12-10, branch `feat/tmux` (off `feat/server-mode` at 23d63cb). Nothing here is built yet.

Every claim has its source next to it. "Observed" means checked on the laptop (Debian 13 in WSL2) on 2026-12-10. "Inference" means no source says so directly. Versions and commits were read from GitHub on 2026-12-10.

---

## 1. Findings

### 1.1 tmux itself

| Fact | Source |
| :--- | :--- |
| Debian 13 ships tmux **3.5a-3**; trixie-backports has 3.7c-1~bpo13+1. Debian 12: 3.3a. Ubuntu 24.04: 3.4. Ubuntu 22.04: 3.2a. Fedora 44/45: 3.8. Arch: 3.8a. Upstream 3.8a came out 2026-12-09. | packages.debian.org/trixie/tmux, packages.ubuntu.com/noble/tmux, packages.fedoraproject.org/pkgs/tmux/tmux, archlinux.org/packages/extra/x86_64/tmux, github.com/tmux/tmux/releases |
| tmux 3.5a loads **every** file that exists in `/etc/tmux.conf:~/.tmux.conf:$XDG_CONFIG_HOME/tmux/tmux.conf:~/.config/tmux/tmux.conf`, in that order. A leftover `~/.tmux.conf` therefore still loads before ours. | `Makefile.am` line 14 and `cfg.c` line 89 at tag 3.5a |
| The `tmux-256color` terminfo entry is in `ncurses-base` (Essential), so it exists on every Debian 13. It has `Smulx` and `Ms`. | `dpkg -S tmux-256color` (observed); infocmp |
| 3.5a defaults: escape-time 10 (was 500 before 3.5), extended-keys off, focus-events off, history-limit 2000, set-clipboard external, monitor-bell on, bell-action any, visual-bell off, allow-passthrough off. | github.com/tmux/tmux/blob/3.5a/options-table.c, CHANGES |
| WezTerm sends `TERM=xterm-256color` and tmux 3.5a doesn't detect it, so `RGB` (true colour), `usstyle` (undercurl, coloured underlines) and `extkeys` must be added with `terminal-features`. `RGB` is the official flag; `Tc` is older. | tmux 3.5a tty-features.c, tty-keys.c; wezterm.org/faq.html; github.com/tmux/tmux/wiki/FAQ |
| Shift+Enter reaches an app in tmux only if `extended-keys` is on **and** the outer terminal has the `extkeys` feature. WezTerm honours the xterm modifyOtherKeys request (`CSI >4;Nm`). | tmux 3.5a tty.c; wezterm.org/config/key-encoding.html |
| Claude Code's own tmux recipe: `extended-keys on`, `terminal-features 'xterm*:extkeys'`, `focus-events on`, `allow-passthrough on`. Ctrl+J always gives a newline. | code.claude.com/docs/en/terminal-config (configure tmux); code.claude.com/docs/en/interactive-mode |
| `allow-passthrough` lets any program in a pane write raw escape sequences to the outer terminal. With WezTerm, Claude's notification is just the bell (`preferredNotifChannel: "terminal_bell"`), which needs no passthrough. The desktop-notification route exists only for Ghostty, Kitty and iTerm2. | tmux(1) 3.5a; tmux FAQ ("use with care"); code.claude.com/docs/en/terminal-config |
| A nested outer tmux needs `set-clipboard on` so OSC 52 from the inner one gets through. With `on`, any program in a pane can set the clipboard. | github.com/tmux/tmux/wiki/Clipboard |
| WezTerm accepts OSC 52 set and clear, and ignores read requests. | wezterm.org/escape-sequences.html |
| If the socket is removed, sending `SIGUSR1` to the server recreates it. | tmux(1) 3.5a |
| tmux `-D` runs the server in the foreground (since 3.2), which suits a `Type=simple` systemd unit. | tmux(1); CHANGES 3.1c→3.2 |
| tmux keeps its socket in `/tmp/tmux-UID/`. **Debian 13 mounts `/tmp` as tmpfs and empties anything older than 10 days** (`q /tmp 1777 root root 10d`). A server left detached for 10 days can lose its socket, and `tmux attach` then says there is no server. | `/usr/lib/tmpfiles.d/tmp.conf` and `findmnt /tmp` (observed); tmux(1) |
| History memory: each cell takes 5 bytes, plus 23 more for RGB or non-ASCII cells, which is most of Claude Code's output. 50 000 lines × 100 columns is about 25 MB per pane for plain text, up to about 140 MB at worst. history-limit applies only to new windows. | Estimate from tmux 3.5a tmux.h; tmux(1) |

### 1.2 Keys

| Fact | Source |
| :--- | :--- |
| Claude Code uses Ctrl+A, B, C, D, G, J, K, L, O, R, S, T, U, W, Y, Shift+Tab and Esc Esc. Ctrl+B backgrounds a task, and the docs say tmux users press it twice. Ctrl+Space isn't used. | code.claude.com/docs/en/interactive-mode |
| zsh (emacs keymap): `^A` beginning-of-line, `^B` backward-char, `^@` (Ctrl+Space) set-mark-command. | `bindkey` (observed) |
| LazyVim uses `<C-Space>` for treesitter incremental selection. | github.com/LazyVim/LazyVim lua/lazyvim/plugins/editor.lua |
| There's no upstream example of the F12 "outer tmux off" toggle. It can be built from documented pieces: `prefix None`, the `key-table` option, `client_key_table` and `refresh-client -S`. | tmux(1) 3.5a |

### 1.3 Neovim navigation

| | vim-tmux-navigator | smart-splits.nvim |
| :--- | :--- | :--- |
| Version | commit fb217852ef (2026-11-18); only tag is v1.0 (2015) | v3.0.0 (2026-10-08); tmux support is the separate plugin smart-splits-nvim/backend-tmux, commit 9e9e6aa9b3 (2026-10-02), untagged |
| How it detects Neovim | `ps -t #{pane_tty} \| grep` on every keypress | pane option `@pane-is-vim`, checked with `if -F`, so nothing forks |
| tmux side | plugin file or bind lines | bind lines from its README; no tmux plugin needed |
| WezTerm | no | has a WezTerm backend |
| Nested over SSH | officially not supported | not supported |
| Sources | github.com/christoomey/vim-tmux-navigator | github.com/smart-splits-nvim/smart-splits.nvim, github.com/smart-splits-nvim/backend-tmux |

Both take Ctrl+H/J/K/L in every non-Neovim pane, which steals Claude's Ctrl+J (newline), Ctrl+K and Ctrl+L. The tmux bindings therefore have to pass those keys through to Claude panes too. Observed: the desktop app's Claude process shows up as `2.1.341-6bd0a1e`, not `claude`, so `pane_current_command` isn't reliable for spotting Claude. A pane option set by the helper (`@pane-is-claude`) is.

### 1.4 Session tools and persistence

| Fact | Source |
| :--- | :--- |
| Any tmux plugin can be loaded with `run-shell <dir>/<name>.tmux` from a chezmoi archive. None of resurrect, continuum, sessionx or vim-tmux-navigator needs TPM or writes into its own folder, so `exact = true` works. | READMEs ("manual installation"); tpm docs/how_to_create_plugin.md; plugin source at the commits below |
| tmux-resurrect (cff343c, 2023-03-06; 312 open issues) and tmux-continuum (0698e8f, 2024-01-20; 97 open issues) are effectively unmaintained. Resurrect restarts programs fresh rather than resuming them. | github.com/tmux-plugins/tmux-resurrect, …/tmux-continuum |
| With `@continuum-boot` off, continuum runs `systemctl --user disable tmux.service` at every config load. | continuum scripts/handle_tmux_automatic_start.sh; issue #121 |
| Resurrect issue #602 (2026-11-09): an empty pane title, which Claude Code sets, shifts the saved fields and restores panes in the wrong folder. Not reproduced. | github.com/tmux-plugins/tmux-resurrect/issues/602 |
| sesh v2.36.0 (2026-12-08, MIT) is one Go binary. It does zoxide and fzf natively, plus per-project `sesh.toml`. The aqua registry has it with a sha256 checksums file. mise's registry has no short name for it, so it's written `"aqua:joshmedeski/sesh"`. | github.com/joshmedeski/sesh; aqua-registry pkgs/joshmedeski/sesh/registry.yaml |
| tmuxinator (v3.4.3) needs Ruby, tmuxp needs Python, smug (v0.3.19) is Go with an aqua entry, and tmux-sessionx is an fzf plugin with no releases. | release pages for each |
| **Red flag:** sesh's README has an "Agent skill" section that tells coding agents to run `npx skills add joshmedeski/sesh`, and the repo has a CLAUDE.md. Not acted on. | github.com/joshmedeski/sesh#agent-skill |
| Debian builds systemd with `KillUserProcesses=no`, so a tmux started from SSH survives logout without linger. User services stop 10 s after the last logout unless linger is on. | Debian systemd 257.13 debian/rules; logind.conf(5) on trixie |
| A user may enable linger for themself without a password (`set-self-linger` is allowed for any session) **only if `polkitd` is installed**. polkitd is optional on Debian 13, so a minimal VPS needs root to run `loginctl enable-linger USER` once. | systemd 257.13 src/login/org.freedesktop.login1.policy, logind-dbus.c; `apt-cache` (Debian 13) |
| With linger on, the user manager starts at boot and stays after logout, so a user unit's tmux survives both. | loginctl(1) |

### 1.5 Claude Code

| Fact | Source |
| :--- | :--- |
| `CLAUDECODE=1` is set in Bash tool shells, hooks, the status line, tmux sessions Claude starts, and stdio MCP servers. `CLAUDE_CODE_CHILD_SESSION=1` is set too (v2.1.172+). | code.claude.com/docs/en/env-vars; observed |
| The Bash tool "starts a non-interactive shell, sources `~/.zshrc` …, and applies the aliases, functions, and shell options it captures". No setting turns this off. | code.claude.com/docs/en/tools-reference (Bash tool behavior) |
| Observed: in the agent shell `[[ -o interactive ]]` is false and `[[ -o login ]]` is true. The snapshot starts with `unalias -a`, then re-adds all 621 aliases, including `ls`→eza and `cat`→bat. In this session `ls -t` failed because eza reads `-t` as `--time FIELD`. | `~/.claude/shell-snapshots/` (observed) |
| Remote Control: `claude --remote-control` (`--rc`) starts an interactive session with it on. `/remote-control` turns it on inside a session. `remoteControlAtStartup: true` in `~/.claude/settings.json` (user scope only) turns it on for every session. It needs a claude.ai login, not an API key, and `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC` turns it off. An interactive process carries one remote session and keeps retrying when the network drops. The docs say to run it inside tmux over SSH. | code.claude.com/docs/en/remote-control |
| `--continue` resumes the latest conversation **in the current folder**. `--resume <id>` finds one by id across projects. Two processes resuming the same conversation write to one transcript and can lose messages. Background Bash, subagents and MCP connections don't survive a restart. | code.claude.com/docs/en/sessions; cli-reference |
| Transcripts are deleted after `cleanupPeriodDays`, **default 30**. After that, `--continue` in an idle project starts fresh. | code.claude.com/docs/en/claude-directory |
| `DISABLE_AUTOUPDATER=1` stops background updates only; `DISABLE_UPDATES=1` also blocks `claude update`. Updates apply at the next start. A binary deleted under a running session can crash it. mise keeps each version in its own folder, so `mise install` doesn't touch a running one (inference). | code.claude.com/docs/en/setup |
| Credentials are in `~/.claude/.credentials.json` (mode 0600). `claude auth status --text` shows when the login ends. Using Claude doesn't extend it, and Remote Control disconnects when it ends. | code.claude.com/docs/en/authentication |
| No documented limit on how many sessions run at once under one login; they share one usage pool. Minimum 4 GB RAM, and a warning appears at 2.5 GB heap. | code.claude.com/docs/en/setup, troubleshooting |
| Notifications: `preferredNotifChannel: "terminal_bell"`. Notification hooks match `permission_prompt`, `idle_prompt` and others. Remote Control can send phone pushes ("Push when actions required"). | code.claude.com/docs/en/terminal-config, hooks, remote-control |

### 1.6 Terminals on Windows: Windows Terminal vs WezTerm

Observed on the laptop: Windows Terminal 1.25.3131.0, Windows build 26300, no WezTerm. Server profiles in Windows Terminal run Windows' own `ssh.exe`, not WSL's.

| Fact | Source |
| :--- | :--- |
| Windows Terminal supports the kitty keyboard protocol since 1.25 (first in preview 1.25.622.0, 2026-03-05), so Shift+Enter reaches an app that asks for it. 1.25.3131 keeps the mode across screen switches. | github.com/microsoft/terminal/releases/tag/v1.25.622.0, PR #19817, …/v1.25.3131.0; devblogs.microsoft.com/commandline/windows-terminal-preview-1-25-release |
| Claude Code lists "Windows Terminal 1.25 or later" as Shift+Enter "works without setup". | code.claude.com/docs/en/terminal-config |
| Windows Terminal does **not** support xterm modifyOtherKeys (issue #13792 open), which is what tmux asks for. | github.com/microsoft/terminal/issues/13792 |
| **No tmux version speaks the kitty keyboard protocol**, to the terminal or to apps (CHANGES through the unreleased 3.9). tmux 3.5a asks the outer terminal for modifyOtherKeys and parses both `CSI 27;m;k~` and `CSI k;m u` input. So **inside tmux, Shift+Enter from Windows Terminal arrives as a plain Enter**, unless Windows Terminal is told to send `CSI 13;2u` (a `sendInput` action on `shift+enter`). Claude's docs give the tmux side. | github.com/tmux/tmux CHANGES, tty-features.c and tty-keys.c at 3.5a; learn.microsoft.com/windows/terminal/customize-settings/actions |
| Windows Terminal supports OSC 52 clipboard writes (`compatibility.allowOSC52`, default true; since 1.25 only while focused), undercurl and coloured underlines (since 1.19/1.20), true colour, OSC 8 links and focus events. The bell can be `audible`, `window`, `taskbar` or `all`. Desktop notifications (OSC 777) exist only in the 1.26 preview. | Windows Terminal 1.25 profiles.schema.json; devblogs preview 1.20; learn.microsoft.com/windows/terminal/customize-settings/profile-advanced |
| The ConPTY rewrite in Windows Terminal 1.22 passes VT through instead of redrawing, which is why undercurl and OSC 52 now reach the terminal. | devblogs.microsoft.com/commandline/windows-terminal-preview-1-22-release |
| **Why the kitty protocol didn't work in WezTerm with WSL:** on Windows, WezTerm's `allow_win32_input_mode` defaults to true and wins over the other encodings, and its bundled ConPTY (1.22.250204002 in nightlies; older in the 2024 stable release) predates the kitty protocol. WezTerm's FAQ also says ConPTY strips undercurl. The way around ConPTY is an SSH domain into an sshd inside WSL with WezTerm installed there. | wezterm.org/config/key-encoding.html; github.com/wezterm/wezterm/tree/main/assets/windows/conhost; wezterm.org/faq.html |
| WezTerm's last stable release is 20240203-110809-5046fc22. Nightlies are current, commits picked up again in mid-2026, and there's no maintenance statement. SSH domains need the same WezTerm on the remote; Debian has no package. Unix domains through WSL work only on WSL 1. | github.com/wezterm/wezterm/releases; wezterm.org/multiplexing.html; packages.debian.org |
| Ghostty has no Windows build. Alacritty 0.17.0 has no tabs and no settings UI. Rio 0.5.32 is pre-1.0. All of them still go through ConPTY for WSL. | ghostty.org/docs/install/binary; Alacritty and Rio release pages |

**Conclusion:** standardise on Windows Terminal, the one you already like. It has a settings UI, active releases, the kitty protocol for Claude outside tmux, OSC 52 and undercurl. One `sendInput` binding covers Shift+Enter inside tmux. WezTerm would only do better with an SSH-domain setup inside WSL, and its stable release is from 2024. Keep tmux for multiplexing everywhere.

### 1.7 Terminal tools (mise, aqua backend, sha256 in mise.lock)

The aqua and github backends record a sha256 per platform. cargo, go and npm record only a version. ubi is deprecated (removed after 2026.11.14). `mise install --locked` refuses a tool that isn't in the lock. (mise.jdx.dev/dev-tools/mise-lock.html, mise.jdx.dev/dev-tools/backends/ubi.html)

| Tool | Replaces | Version (date) | Licence | mise entry | Verdict |
| :--- | :--- | :--- | :--- | :--- | :--- |
| sesh | session picking | 2.36.0 (2026-12-08) | MIT | `aqua:joshmedeski/sesh` | everywhere |
| btop | top/htop | 1.4.8 (2026-10-25) | Apache-2.0 | `btop` | everywhere; mise's own registry test is still disabled, so check that `mise lock` works first |
| dust | du | 1.2.8 (2026-11-25) | Apache-2.0 | `dust` | everywhere (already aliased, never installed) |
| duf | df | 0.9.1 (2025-09-08) | MIT | `duf` | everywhere (already aliased, never installed) |
| delta | git's pager | 0.23.0 (2026-11-28) | MIT | `delta` | everywhere; needs `core.pager` in the git config |
| doggo | dig | 1.4.2 (2026-10-22) | GPL-3.0 | `doggo` | optional |
| tealdeer | tldr | 1.9.1 (2026-10-24) | Apache-2.0 | `tealdeer` | optional; downloads pages on `tldr --update` |
| glow | Markdown viewer | 3.1.0 (2026-12-01) | MIT | `glow` | PC |
| yazi | file manager | 26.9.1 (2026-09-01) | MIT | `yazi` | PC |
| hyperfine | `time` | 2.0.0 (2026-10-07) | Apache-2.0 | `hyperfine` | PC |
| xh | curl/httpie | 0.26.3 (2026-10-21) | MIT | `xh` | PC |
| atuin | Ctrl+R history | 18.27.0 (2026-12-09) | MIT | `atuin` | skip for now: syncs to api.atuin.sh by default and checks for updates |
| zsh-abbr | aliases | 6.5.2 | CC BY-NC-SA 4.0 + Hippocratic (MIT until 2021-09-15) | — | skip: not open source |
| gdu | ncdu | 6.0.0 (2026-12-07) | MIT | `gdu` | skip for now: a new major release 3 days old |
| tmux via mise | — | 3.8a | ISC | `aqua:tmux/tmux-builds` | skip: the distro package is enough, and the build is one day old |

Sources: each tool's GitHub releases page; github.com/jdx/mise/tree/main/registry; github.com/aquaproj/aqua-registry; github.com/atuinsh/atuin crates/atuin-client/config.toml; zsh-abbr commit cfe5abb2.

### 1.8 Aliases and agents

| Fact | Source |
| :--- | :--- |
| zsh expands aliases in non-interactive shells too (`ALIASES` is on in every mode). They expand when a line is read, so aliases from a sourced snapshot apply to every later command. `INTERACTIVE` is decided at startup and can't change. | zsh.sourceforge.io/Doc/Release/Options.html; Shell-Grammar.html#Aliasing |
| Because the snapshot is taken in a non-interactive shell (docs, observed), anything in `.zshrc` behind `[[ -o interactive ]]` stays out of it. `$CLAUDECODE` is a second guard. | 1.5 above |
| Oh My Zsh can skip plugin aliases: `zstyle ':omz:plugins:*' aliases no`, set before `oh-my-zsh.sh` is sourced. The pinned commit f79c2db supports it (lines 284–285). The README calls it a testing feature. | github.com/ohmyzsh/ohmyzsh#skip-aliases |
| A tmux server started from inside an agent copies `CLAUDECODE=1` into every new pane's environment, so the owner's own panes there would lose their aliases. `set-environment -gu CLAUDECODE` in tmux.conf prevents that (inference). | tmux(1) global environment |
| Problems in today's `aliases.zsh`: `ld=lazydocker` hides `/usr/bin/ld` (the linker) once lazydocker is installed. `usage` (`du -sh ./*`) turns into `dust -sh` once dust is installed, because aliases expand inside aliases. `du`/`df`/`ls`/`cat` change output and flags for agents today. | observed in zsh |
| 02e88ef removed `gclean` and `gnuke` versions that deleted without asking, a `gpf` that dropped `--force-if-includes`, and `dprune -af`. Rule taken from it: no alias may be riskier than the command or plugin alias it replaces. | `git show 02e88ef` |
| The OMZ `tmux` plugin aliases `tmux` itself. Keep it out of `plugins=()`. | github.com/ohmyzsh/ohmyzsh/blob/master/plugins/tmux/README.md |

### 1.9 Files between Windows and WSL

| Fact | Source |
| :--- | :--- |
| **Probable cause of the earlier Explorer trouble:** Neovim's `vim.ui.open` (`gx`) tries `xdg-open`, then `wslview`, then `explorer.exe`, and passes the **Linux path unconverted**. Neither of the first two is installed here, so Explorer gets `/home/...`. `explorer.exe` also always exits 1. | github.com/neovim/neovim runtime/lua/vim/ui.lua (also at v0.12.6); learn.microsoft.com/windows/wsl/filesystems; github.com/microsoft/WSL/issues/6565 |
| wslu (`wslview`) is archived upstream (2026-10-21) and has no Debian 13 package. `wsl-open` (npm 2.2.1) was last published 2023-10-21 and goes through `powershell.exe`. Nothing in the repo calls it: `markdown-preview.lua.tmpl` starts Firefox directly. | codeberg.org/wslutilities; gitlab.com/4U6U57/wsl-open; repo (observed) |
| `wslpath -w` / `-u` convert both ways, including `\\wsl.localhost\…` paths and spaces. `wsl.exe -e` runs a program without a shell, so `.zshrc` and mise shims don't load (`wsl.exe -d Debian -- command -v nvim` finds nothing). | observed (wsl.exe 2.7.3.0) |
| PowerToys **Peek** (Space in Explorer) previews code (Monaco, syntax highlighted), Markdown, images, PDFs, Office files and more; Enter opens the file in its default app. The **File Explorer add-ons** show the same in Explorer's preview pane (150+ code extensions). Observed: both are already on in PowerToys 0.97.2; 0.102.3290.0 is current and adds a plain-text fallback and SQLite. Whether they work on `\\wsl.localhost` files isn't documented. | learn.microsoft.com/windows/powertoys/peek; …/powertoys/file-explorer; github.com/microsoft/PowerToys/releases |
| VS Code: `code .` from WSL opens a window running in WSL. Opening a `\\wsl.localhost` path from Windows needs `security.allowedUNCHosts` to include `wsl.localhost`, after which it offers "Reopen Folder in WSL". Its Windows 11 "Open with Code" menu entry has broken several times (1.109, 1.110, 1.114). | code.visualstudio.com/docs/remote/wsl; github.com/microsoft/vscode issues 182055, 294391, 299381, 307534 |
| An Explorer menu entry needs no admin rights: `HKCU\Software\Classes\*\shell\<verb>\command` (files) and `…\Directory\shell\…` (folders). On Windows 11 these show under "Show more options"; the top-level menu needs a packaged app. `wt.exe -w 0 new-tab -p Debian …` opens a tab in the open window, and `;` in a path breaks wt's command line. | learn.microsoft.com/windows/win32/shell/context-menu-handlers; learn.microsoft.com/windows/terminal/command-line-arguments |

### 1.10 Finding your way around your own dotfiles

| Fact | Source |
| :--- | :--- |
| Already there: Alt+A (fzf over aliases), OMZ `aliases` (`als`, grouped by command), `you-should-use` (reminds you after you type a command that has an alias), `alias-finder` (only when called). They show *what* an alias runs, not *why*. LazyVim's which-key shows each mapping's `desc` (`<leader>sk` searches all keys). Observed: `lua/config/keymaps.lua` has six mappings without `desc`. | OMZ plugin READMEs; github.com/MichaelAquilina/zsh-you-should-use; LazyVim editor.lua |
| tmux: `bind -N "note"` attaches a note to a key, and the default `prefix ?` lists only keys with notes. A binding without `-N` is invisible there. | tmux(1) 3.5a; key-bindings.c |
| **Esc Esc clash (observed):** the OMZ `sudo` and `thefuck` plugins both bind Esc Esc. thefuck loads later and wins, so sudo's Esc Esc does nothing. | `bindkey '\e\e'` (observed) |
| thefuck: last release 3.32 (2022-01-02). Upstream breaks on Python 3.12+ (`imp` removed, #1381 open). Debian's 3.32-0.3 patches that and works on Python 3.13. The maintained replacement **pay-respects** 0.9.0 is AGPL-3.0, and its release ships a module that asks to send failed commands to an AI service unless disabled. | github.com/nvbn/thefuck; issue #1381; observed; github.com/iffse/pay-respects (module-request-ai README) |
| navi 2.24.0 (2025-01, only a beta since) turns `.cheat.md` files into an interactive picker. tmux-which-key has no releases, needs Python to build its menus, and binds Ctrl+Space at root by default, which clashes with zsh's autosuggest key and the planned prefix. | github.com/denisidoro/navi; github.com/alexwforsythe/tmux-which-key |
| A personal Claude Code skill lives in `~/.claude/skills/NAME/SKILL.md`. Only its description loads at startup (description + `when_to_use` ≤ 1 536 characters); the body loads when used; keep it under 500 lines. `` !`cmd` `` injection aborts the skill if the command fails. | code.claude.com/docs/en/skills |

---

## 2. Proposal

### 2.1 Files

| New source path | Becomes | Notes |
| :--- | :--- | :--- |
| `home/dot_config/tmux/tmux.conf.tmpl` | `~/.config/tmux/tmux.conf` | One file, with `{{ if .is_server }}` parts. Safe to load twice. |
| `home/dot_local/bin/executable_claude-session` | `~/.local/bin/claude-session` | Attach to or create a tmux session that runs Claude. Every machine. |
| `home/dot_config/nvim/lua/plugins/smart-splits.lua` | `~/.config/nvim/lua/plugins/` | smart-splits.nvim + backend-tmux, pinned in `lazy-lock.json`. PC and server. |
| `home/dot_local/bin/executable_dots` | `~/.local/bin/dots` | Cheatsheet, tool list and checks for this machine (2.10). |
| `home/dot_claude/skills/dotfiles/SKILL.md` | `~/.claude/skills/dotfiles/SKILL.md` | Lets Claude answer "how do I … with my dotfiles" (2.10). Only this folder in `~/.claude` is managed. |
| `docs/USAGE.md` | — | Workflow guide: a day with tmux, Claude, Neovim and the tools (2.10). |
| `home/dot_config/nvim/lua/config/wsl.lua` (or in `autocmds.lua`) | | WSL only: `vim.ui.open` converts the path and calls `explorer.exe` (2.9). |
| `home/dot_local/bin/executable_nvim-win` | `~/.local/bin/nvim-win` | PC: opens a Windows path in Neovim (for the Explorer menu entry). |
| `windows/explorer-menu.ps1`, `windows/terminal.md` | — (not applied) | Script you run on Windows to add or remove "Edit in Neovim (WSL)"; the Windows Terminal settings to add, with reasons (2.9). |
| changes: `aliases.zsh`, `keybindings.zsh`, `dot_zshrc`, `server.zsh.tmpl`, `00-common.toml`, `config.toml`, `mise.lock`, `lazy-lock.json`, `keymaps.lua` (`desc`), both package scripts (+ `tmux`), `git/config.tmpl` (delta), `.chezmoiignore`, `tests/ci.sh`, `README.md` | | |

No `.chezmoiexternal.toml` entries unless resurrect is chosen (2.6).

### 2.2 Key map

Prefix: **Ctrl+Space on PCs** and **Ctrl+B on servers**. That makes nesting natural: the PC's tmux takes Ctrl+Space, and the server's takes Ctrl+B, which works there even before the dotfiles are applied. Pressing a prefix twice sends it on.

| Keys | Action | Where |
| :--- | :--- | :--- |
| prefix prefix | send the prefix through (to an inner tmux, or Ctrl+B twice for Claude's "background") | both |
| prefix `\|` / `-` | split right / down in the pane's folder | both |
| prefix `c` | new window in the pane's folder | both |
| prefix `h j k l` | go to the pane left/down/up/right | both |
| prefix `H J K L` | resize by 5, repeatable | both |
| Ctrl+H/J/K/L (no prefix) | move between panes and Neovim splits; **sent through unchanged in Neovim and Claude panes** | both |
| prefix `r` | reload the config | both |
| prefix `s` / `w` | built-in session / window tree | both |
| prefix `S` | sesh picker in a popup (zoxide folders + sessions) | both |
| prefix `C` | ask for a name, then `claude-session NAME` in the current folder | both |
| prefix `[`, then `v`, Ctrl+V, `y` | copy mode (vi keys): select, rectangle, copy via OSC 52; a mouse drag copies too | both |
| F12 | turn this tmux's keys off so everything goes to the inner one; status shows `OFF`; F12 again turns them back on | PC |
| prefix `?` | built-in list of keys; every binding above has a `bind -N` note so it shows there | both |
| prefix `/` | `dots` cheatsheet in a popup | both |

zsh gets `bindkey '^[[13;2u' accept-line`, so the Shift+Enter sequence from Windows Terminal acts as Enter in a plain shell instead of printing junk.

### 2.3 What differs between PC and server

| | PC | Server |
| :--- | :--- | :--- |
| prefix | Ctrl+Space | Ctrl+B |
| status label | `#h` | `server_name` from the machine's chezmoi config, else `#h` (nothing in the repo) |
| status colour | grey | dark red, plus a `SERVER` badge |
| F12 toggle | yes | no |
| history-limit | 50 000 | 10 000 |
| tools | everywhere set + PC set | everywhere set |
| `DISABLE_UPDATES=1` | — | yes (it already has `DISABLE_AUTOUPDATER=1`) |

Shared settings: `tmux-256color`, `RGB:usstyle:extkeys` for `xterm*`, `extkeys` for `tmux*` (nested), `extended-keys on`, `focus-events on`, `escape-time 10`, `set-clipboard on`, `allow-passthrough off`, mouse on, base-index 1, renumber-windows, set-titles, bell shown in the status line and passed to the outer terminal (`monitor-bell on`, `bell-action any`, `visual-bell off`), `set-environment -gu CLAUDECODE`, and no `#()` shell calls in the status line.

### 2.4 Agent-safety rules for aliases

1. **No aliases in agent or non-interactive shells.** `aliases.zsh` starts with `[[ -o interactive && -z $CLAUDECODE ]] || return`. `dot_zshrc` sets `zstyle ':omz:*' aliases no` under the same condition, before Oh My Zsh loads, so the git and eza plugin aliases stay out too. Checked by tests: a non-interactive zsh and an interactive one with `CLAUDECODE=1` both see `ls` and `cat` as plain commands.
2. **No alias is riskier than what it replaces** (from 02e88ef). No `alias -g`, no new alias named after a real program (such as `ld`, `cc` or `ts`).
3. **Scripts, not aliases, for anything an agent may call** (`claude-session`).

Changes and additions (interactive shells only):

| Name | Does | Note |
| :--- | :--- | :--- |
| `ld` → `lzd` | lazydocker | stops hiding the linker |
| `du`/`df` → `dus`/`dfs` | dust / duf | the flags differ (`du -sh` isn't `dust -sh`); `usage` uses `command du` |
| `ls`, `cat` | eza / bat | kept for people, gone for agents by rule 1 |
| `t [name]` | attach to or create a session (default: the folder's name); switches instead of nesting inside tmux | new |
| `ta NAME`, `tl`, `tk NAME` | attach, list, kill session | same names as OMZ's tmux plugin, without loading it |
| `tf` | pick a session with fzf | new |
| `s` | sesh picker | new |
| `cs [name]` | `claude-session` | new |
| `clc`, `clr` | `claude --continue`, `claude --resume` | new |

### 2.5 Claude on servers

`claude-session [NAME] [DIR]`, a POSIX shell script:

1. The session is called `cl-NAME`. NAME defaults to the folder's name, and DIR to the current folder.
2. If the tmux socket is missing but the user's tmux server is still running (Debian 13 empties `/tmp` after 10 days), it sends `SIGUSR1` so tmux recreates the socket.
3. If `cl-NAME` exists, it attaches, or switches when already inside tmux.
4. It refuses to start a second Claude in a folder that another `cl-*` session already runs Claude in, because two processes resuming one conversation lose messages.
5. Otherwise it creates the session detached in DIR, marks the pane `@pane-is-claude`, and runs `claude --continue --remote-control`, falling back to `claude --remote-control` when there's nothing to continue. When Claude exits, the pane drops to a login shell instead of closing. `CLAUDE_SESSION_RC=0` leaves Remote Control off.
6. `--detach` creates the session without attaching (for scripts and tests).

What survives what:

| Event | Result |
| :--- | :--- |
| SSH drops, laptop sleeps, device switch | Everything keeps running. Reattach with `cs NAME` from any machine, or use Remote Control, which stays connected because the process never stopped. |
| Claude crashes or is quit | The pane stays open. `cs NAME` again, or `clc`, continues the conversation. |
| Claude is updated (new commit applied) | The running session keeps the old version until it restarts. |
| Reboot (always a manual act; no automatic reboots) | tmux and Claude stop. After logging in, `cs NAME` continues the conversation with Remote Control on again. Background tasks and MCP connections don't come back. |

Optional systemd user unit (only if you choose it): `~/.config/systemd/user/tmux-server.service` runs `tmux -D` (never call it `tmux.service`, which continuum disables), plus an optional list of `cs --detach` sessions to start at boot. It needs linger, which needs root on any machine without polkitd, so it would be a documented step you run. **Recommendation: not now.** Reboots only happen when you do them, so `cs NAME` afterwards does the same job with nothing running unattended.

Per-machine Claude settings, documented in the README rather than managed. `~/.claude/settings.json` is also written by `/config`, so chezmoi would fight it:
- `cleanupPeriodDays`: raise it on servers (for example 365), or `--continue` loses conversations idle for more than 30 days.
- `preferredNotifChannel: "terminal_bell"`: the bell shows in tmux's status line and reaches Windows Terminal (`bellStyle: "all"` makes it a sound plus a taskbar flash).
- Phone pushes: `/config` → "Push when actions required".
- Risks to note there: one conversation per folder; RAM (4 GB minimum, warning at 2.5 GB heap); the login ends on its own date (`claude auth status --text`); `~/.claude/.credentials.json` is readable by anything running as that account.

### 2.6 Plugins and installs (each is its own yes)

| # | Install | Version, origin | Pinned by | Where |
| :--- | :--- | :--- | :--- | :--- |
| 1 | tmux | 3.5a-3, Debian 13 main (not backports, to match the servers) | apt | laptop now; PC and server package scripts install it only if missing |
| 2 | sesh | 2.36.0, github.com/joshmedeski/sesh releases | mise.lock sha256 (aqua) | everywhere |
| 3 | btop | 1.4.8, aristocratos/btop | mise.lock sha256 | everywhere |
| 4 | dust | 1.2.8, bootandy/dust | mise.lock sha256 | everywhere |
| 5 | duf | 0.9.1, muesli/duf | mise.lock sha256 | everywhere |
| 6 | delta | 0.23.0, dandavison/delta (+ `core.pager = delta` in the git config) | mise.lock sha256 | everywhere |
| 7 | glow | 3.1.0, charmbracelet/glow | mise.lock sha256 | PC |
| 8 | yazi | 26.9.1, sxyazi/yazi | mise.lock sha256 | PC |
| 9 | hyperfine | 2.0.0, sharkdp/hyperfine | mise.lock sha256 | PC |
| 10 | xh | 0.26.3, ducaale/xh | mise.lock sha256 | PC |
| 11 | doggo (optional) | 1.4.2, mr-karan/doggo | mise.lock sha256 | everywhere |
| 12 | tealdeer (optional) | 1.9.1, tealdeer-rs/tealdeer | mise.lock sha256 | everywhere |
| 13 | smart-splits.nvim + backend-tmux | v3.0.0 + commit 9e9e6aa9b3 | `lazy-lock.json` commits | PC and server |
| 14 | tmux-resurrect + tmux-continuum (not recommended) | cff343c + 0698e8f | `.chezmoiexternal.toml` archives | — |
| 15 | PowerToys upgrade (optional) | 0.97.2 → 0.102.3290.0, github.com/microsoft/PowerToys releases | Windows installer, by you | PCs |
| 16 | pay-respects (not recommended) | 0.9.0, `aqua:iffse/pay-respects`, AGPL-3.0, AI module off | mise.lock sha256 | — |
| — | removal: `npm:wsl-open` | replaced by the `vim.ui.open` fix and `winopen` | — | PCs |

New mise entries use exact versions (`"2.36.0"`), not `latest`.

### 2.7 Trade-offs weighed

- **Plugins vs none:** everything chosen works with bind lines in tmux.conf. Resurrect and continuum are unmaintained, restart programs fresh, and have an open bug with Claude panes. Persistence comes from the tmux server staying up and `claude --continue`.
- **sesh vs tmuxinator, smug, sessionx:** one checksummed Go binary that uses zoxide and fzf, which are already installed. tmuxinator needs Ruby on servers.
- **smart-splits vs vim-tmux-navigator:** no fork per keypress, and a WezTerm backend if that's wanted later. Cost: two Neovim plugins instead of one.
- **Interactive guard vs abbreviations:** zsh-abbr would be the most robust, but it isn't open source. The guard covers agents according to the docs and what I saw here, and tests check it.
- **Remote Control flag vs `remoteControlAtStartup`:** the flag lives in the dotfiles and only affects sessions started with `cs`. The setting would affect every session on the machine and would have to be set by hand.
- **WezTerm mux:** not usable on the servers and only partly usable through WSL 2. tmux gives one system everywhere.
- **Windows Terminal vs WezTerm:** Windows Terminal wins on polish, settings UI, release cadence and Shift+Enter outside tmux. It loses modifyOtherKeys, which costs one `sendInput` binding (Ctrl+J always works as a fallback). WezTerm's Lua config is more flexible, but the gain needs an SSH domain inside WSL and nightly builds.
- **`set-clipboard on`:** needed for copying from a server through the PC's tmux. The cost is that any program in a pane can set the clipboard. Reading the clipboard stays blocked: tmux answers read requests from its own buffer, and Windows Terminal doesn't serve them.
- **`dots` reads the live files vs a generated cheatsheet:** reading the files at run time means nothing can drift. CI only checks that every entry has a note.
- **thefuck vs pay-respects:** Debian's patched thefuck works, so keep it. pay-respects is maintained, but it's AGPL and ships an AI module that has to be turned off.

### 2.8 Not verified yet (checked during build and step 5)

- Whether ConPTY passes OSC 52 from WSL tmux to Windows Terminal (it should since 1.22). Fallback: `copy-command 'clip.exe'`.
- Whether the `sendInput` Shift+Enter binding reaches Claude inside tmux, both in WSL and on a server over Windows `ssh.exe`, and whether `extended-keys on` is enough or `always` is needed.
- Whether the inner tmux needs `tmux*:extkeys` for Shift+Enter when nested.
- Whether Peek and the preview pane work on `\\wsl.localhost` files (a 10-second test in Explorer).
- Whether the Claude Code process installed by mise is named `claude` (the marker avoids depending on it).
- Whether btop 1.4.8 locks and installs with mise 2026.10.19.
- Whether the alias guard leaves the snapshot without aliases. Check: a new session's Bash tool runs `alias | wc -l` after `chezmoi apply`.

### 2.9 Windows: terminal and files

**Terminal: Windows Terminal everywhere, WezTerm retired.** The settings below go in `windows/terminal.md`, each with its reason, for you to add in the settings UI or settings.json. Windows isn't applied from this repo (`.chezmoiignore`), so nothing changes there by itself.
- `shift+enter` → `sendInput` `"\u001b[13;2u"`: Shift+Enter for Claude inside tmux (1.6). zsh treats it as Enter (2.2).
- `bellStyle: "all"` on the Debian and SSH profiles: Claude's bell becomes a sound plus a taskbar flash.
- `copyOnSelect` is already on. OSC 52 is on by default.

**Files, one tool per job:**

| Job | Tool | What the repo does |
| :--- | :--- | :--- |
| Glance at a file from Explorer | PowerToys Peek (Space) and the preview pane | Nothing to install; already on. `windows/terminal.md` lists the settings worth checking (Monaco wrap, file size). |
| Edit in your main editor from Explorer | "Edit in Neovim (WSL)" in the right-click menu: opens a Windows Terminal tab running Neovim on that file or folder | `windows/explorer-menu.ps1` adds or removes it under `HKCU` (no admin). It asks WSL for your home path, so nothing personal is in the repo. On Windows 11 it's under "Show more options". |
| Edit with a GUI, or a quick look with git and LSP | VS Code with the WSL extension, kept as is | `windows/terminal.md`: `security.allowedUNCHosts: ["wsl.localhost"]`. |
| From Neovim or zsh to Windows | `gx` in Neovim, `winopen [path]` (default app), `reveal [path]` (Explorer with the file selected) | Neovim's `vim.ui.open` is replaced on WSL so it converts the path with `wslpath -w` and ignores Explorer's exit code. `npm:wsl-open` goes. |

A desktop session isn't needed for this. The laptop has the same Windows-side setup, and the desktop gets the same `windows/` steps in the rollout notes. The one desktop-only item is retiring WezTerm, which is your call: uninstall it, or leave it unused.

### 2.10 Discoverability: `dots`, notes everywhere, a Claude skill

One rule: **every alias, function, key binding and tool has a one-line note where it's defined.** Everything below reads those notes, so there is no separate list to keep up to date.

- **Notes:**
  - zsh: a trailing `# note` on each `alias`, function and `bindkey` line; the existing `# ── Section ──` headers become the groups.
  - tmux: `bind -N "note"`.
  - Neovim: `desc` on each mapping (six in `keymaps.lua` are missing one).
  - Tools: a `# replaces …: note` comment beside each mise entry.
- **`dots`** (a script, so agents can run it too):
  - `dots`: fzf over everything, grouped by zsh, tmux, Neovim and tools. Each line shows the name, its note, and where it's defined.
  - `dots tools`: each tool with its locked version, what it replaces, and whether it's installed on this machine.
  - `dots doctor`: PC or server, `chezmoi status`, missing mise tools, zsh plugins skipped for a missing tool, the tmux version, key clashes (like Esc Esc), and the Claude settings from 2.5 that aren't set.
  - Also reachable from tmux with prefix `/`.
- **`docs/USAGE.md`:** a short workflow guide, linked from the README. A day's flow (open the terminal, `t`, `cs`, Neovim, copy from a server, come back on another device), then what to reach for when (`dots`, `prefix ?`, `<leader>sk`, Alt+A).
- **Claude skill `dotfiles`:** a short `SKILL.md` saying "answer from the dotfiles: run `dots --plain`, read README.md and docs/ under `chezmoi source-path`, and cite file:line". It uses plain reads, not `` !`cmd` `` injection, so it can't abort. It loads only when you ask a dotfiles question.
- **Fixes:**
  - The Esc Esc clash: give Esc Esc back to `sudo`; `fuck` stays as a command.
  - Leave `alias-finder` uncalled, and skip navi and tmux-which-key (1.10).
- **CI checks** (in `tests/ci.sh`):
  - Every alias, function and `bindkey` in `zsh/custom/*.zsh` has a note.
  - Every non-default tmux binding has a note (`list-keys -a -N` against a server started with `-f /dev/null`).
  - Every Neovim mapping in `keymaps.lua` has a `desc`.
  - No key is bound twice in zsh.

### 2.11 Scope and order

This is now four pieces of work. Each one is a commit, or a few, on `feat/tmux`, tested before the next starts:

1. tmux, `claude-session`, the alias guard and fixes, Shift+Enter, and the tests.
2. Tools through mise (the installs you choose).
3. Discoverability: notes, `dots`, the skill, `USAGE.md`, and the CI checks.
4. Windows: the `vim.ui.open` fix, `winopen`/`reveal`, `nvim-win`, `windows/explorer-menu.ps1` and `windows/terminal.md`.

Piece 1 is what the servers need. Pieces 3 and 4 can wait without blocking it.
