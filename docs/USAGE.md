# Using these dotfiles

A short guide to what's here and how it fits together day to day. For setup,
see the [README](../README.md). For anything this page skips, run `dots`.

## A day with tmux, Claude and Neovim

1. **Open Windows Terminal** (the Debian profile).
2. **Start a session.** In a project folder, `t` opens a tmux session named
   after the folder, or attaches to it if it already runs; `t NAME` picks the
   name. For Claude, `cs NAME` opens the session `cl-NAME` with Claude
   running in the current folder, or attaches to it. Inside tmux, prefix `C`
   does the same, and prefix `S` (or `s` in the shell) jumps to any session
   or recent folder.
3. **Edit.** `v` opens Neovim. Ctrl+H/J/K/L move between Neovim splits and
   tmux panes as if they were one grid. In a pane running ssh, Neovim or
   Claude, Ctrl+H/J/K/L go to that program instead (in Claude, Ctrl+J is a
   new line); use prefix `h j k l` to move between panes there.
4. **Work on a server.** `ssh` from a tmux pane, then run `t` or `cs NAME`
   on the server. Its prefix is Ctrl+B, the PC's is Ctrl+Space, so each
   tmux gets its own keys; F12 turns the PC's tmux off entirely until you
   press F12 again (the status line shows `OFF`).
5. **Copy from a server.** Drag with the mouse, or prefix `[`, then `v` to
   start, Ctrl+V for a rectangle, `y` to copy. It reaches the Windows
   clipboard through both tmuxes (OSC 52), as long as Windows Terminal has
   focus.
6. **Leave and come back.** Close the terminal, let SSH drop, or let the
   laptop sleep: everything keeps running on the server. From any device,
   `ssh` in and run `cs NAME` again, or open the session in the Claude app or
   on claude.ai/code (Remote Control stays connected because Claude never
   stopped).
7. **After a reboot**, tmux and Claude are gone. `cd` to the project and run
   `cs NAME` (or `cs NAME ~/path/to/project`): it continues the folder's last
   conversation, with Remote Control on again.

Shift+Enter starts a new line in Claude once Windows Terminal has the binding
from [windows/terminal.md](../windows/terminal.md). Ctrl+J also starts a new
line in Claude, because a Claude pane gets Ctrl+J instead of tmux.

On a PC, tmux's prefix Ctrl+Space takes the key from everything inside tmux:

- zsh's grey suggestion: accept it with the Right arrow or End instead.
- Neovim's `<C-Space>` (LazyVim): press Ctrl+Space twice, which sends one
  Ctrl+Space through to Neovim.

## When you forget

| Want | Use |
| :--- | :--- |
| Every alias, function, key and tool, with its note and file:line | `dots`, or `dots WORDS` to search; prefix `/` opens it in tmux, where Enter copies the keys or name (paste with prefix `]`) |
| What the tools are and whether they're installed | `dots tools` |
| Whether this machine is set up right, with a fix for each problem | `dots doctor` |
| tmux keys, built-in ones too | prefix `?` |
| Neovim keys, LazyVim's own too | `<leader>sk` (leader is Space); pressing Space alone shows the next keys |
| An alias, put on the command line | Alt+A |
| An explanation, or help changing something | ask Claude in any session: the `dotfiles` skill answers from these files and cites file:line |

## tmux keys

Prefix: **Ctrl+Space** on a PC, **Ctrl+B** on a server. These are the notes
from `tmux.conf`, which prefix `?` and `dots` also show.

| Keys | What it does |
| :--- | :--- |
| prefix prefix | Send the prefix through (to Claude or an inner tmux) |
| prefix `r` | Reload the tmux config |
| prefix `\|` / `-` | Split right / down, in this pane's folder |
| prefix `c` | New window in this pane's folder |
| prefix `h` `j` `k` `l` | Go to the pane left / below / above / right |
| prefix `H` `J` `K` `L` | Resize the pane (repeats) |
| Ctrl+H/J/K/L | Go to the next pane, or the next Neovim split (panes running ssh, Neovim or Claude get the key) |
| prefix Ctrl+L | Clear the screen (Ctrl+L alone moves panes) |
| prefix `S` | Pick a session or folder (sesh) |
| prefix `C` | Start or open Claude in this folder |
| prefix `/` | Cheatsheet for these dotfiles (`dots`) |
| prefix `s` / `w` | Pick a session / window (built in) |
| prefix `d` | Detach; everything keeps running (built in) |
| prefix `[`, then `v`, Ctrl+V, `y` | Copy mode: start selecting, rectangle, copy |
| mouse drag | Copy what the mouse selected |
| F12 | PC only: keys off, everything goes to the inner tmux; F12 again turns them back on |

In the shell: `t [NAME]` attach or create, `ta NAME` attach, `tl` list,
`tk NAME` end a session, `tf` pick one with fzf.

## Claude on servers

`cs NAME` runs `claude-session`, a script, so tmux keys and agents can use it
too:

- The session is `cl-NAME`; NAME defaults to the folder's name.
- If `cl-NAME` exists, it attaches (or switches, inside tmux). Otherwise it
  starts `claude --continue --remote-control` in the folder, or a new
  conversation when the folder has none yet. `CLAUDE_SESSION_RC=0 cs NAME`
  leaves Remote Control off.
- It refuses to start a second Claude in a folder another `cl-` session
  already has: two of them would lose messages in the same conversation.
- When Claude exits, the pane stays open as a shell. `cs NAME` then lands on
  that shell, not in Claude: type `clc` there to continue the conversation
  (`clr` to pick an older one).

| What happens | What you get |
| :--- | :--- |
| SSH drops, the laptop sleeps, you switch devices | Everything keeps running. `cs NAME` from anywhere, or Remote Control. |
| Claude crashes or you quit it | The pane stays as a shell. `cs NAME`, then `clc`. |
| Claude Code is updated (a new commit applied) | Running sessions keep the old version until Claude restarts. |
| Reboot | tmux and Claude stop. `cs NAME` in the folder continues the conversation. Background tasks and MCP connections don't come back. |

Two settings in each server's `~/.claude/settings.json` matter here, and
`dots doctor` warns about both: `cleanupPeriodDays` (transcripts older than
this, 30 days by default, are deleted, and `--continue` can't find them; set
365) and `preferredNotifChannel: "terminal_bell"` (a waiting Claude rings the
bell, which tmux and Windows Terminal show).

## Windows

[windows/terminal.md](../windows/terminal.md) has the details and the
settings to check. In short:

- **Same prompt everywhere:** PowerShell 7 and cmd look like zsh, and tabs on
  other machines are purple. `windows/shells.ps1` sets this up.
- **Glance at a file:** select it in Explorer and press Space (PowerToys
  Peek), or turn on the preview pane (Alt+P).
- **Edit from Explorer:** right-click, "Edit in Neovim (WSL)" (under "Show
  more options" on Windows 11). `windows/explorer-menu.ps1` adds or removes
  it; it runs `nvim-win` in WSL.
- **GUI editing, diffs, debugging:** VS Code with the WSL extension (`code .`
  from WSL).
- **From WSL to Windows:** `winopen [path]` opens a file in its Windows app or
  a folder in Explorer, `reveal [path]` shows a file selected in Explorer, and
  `gx` in Neovim opens the file or link under the cursor.

## Tools

`dots tools` lists every tool from mise, the version locked in `mise.lock`,
what it replaces, and whether it's installed on this machine. Tools for every
machine are in `home/dot_config/mise/conf.d/00-common.toml`, PC-only ones in
`home/dot_config/mise/config.toml`, each with a note saying what it's for.

## Agents get no aliases

Claude Code copies the aliases and functions of a non-interactive zsh into
the shells it runs commands in. There, `ls` meaning `eza` or `cat` meaning
`bat` would change the output and flags that agents expect, so agent shells
(non-interactive, or with `CLAUDECODE` set) get plain commands: `aliases.zsh`
skips itself, and `~/.zshrc` turns off Oh My Zsh's aliases and zoxide's `cd`.
Anything an agent should be able to run is a script in `~/.local/bin`
instead, like `claude-session` and `dots`.
