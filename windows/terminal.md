# Windows side: Windows Terminal, PowerShell, cmd, files, VS Code, PowerToys

Nothing in `windows/` is applied by chezmoi. On each Windows PC, run the two
scripts: `shells.ps1` for the prompt and Windows Terminal, `explorer-menu.ps1`
for Explorer. The rest are settings to check by hand, with the reason for each.
Checked against Windows Terminal 1.25 and PowerToys 0.97.2.

## One look for every shell

`shells.ps1` gives PowerShell 7, cmd and every Windows Terminal profile the
look of zsh in WSL. Run it in PowerShell 7 from wherever the repo is reachable,
for example `\\wsl.localhost\<distro>\home\<you>\.local\share\chezmoi\windows\`:

```powershell
# See what it would change, without changing anything
pwsh -ExecutionPolicy Bypass -File .\shells.ps1 -WhatIf
# Do it
pwsh -ExecutionPolicy Bypass -File .\shells.ps1
```

It installs nothing: if something is missing, it names it with the winget
command and the tested version, and changes nothing. It saves each file it
changes next to the original as `NAME.backup-DATE`; copy that back to undo.

| Part | What it sets |
| :--- | :--- |
| Prompt | `p10k-rainbow.omp.json`, the look of `.p10k.zsh` as an Oh My Posh theme, in your Windows home folder. One file for both shells. |
| PowerShell 7 | The profile loads the theme. A line that loads another Oh My Posh theme gets commented out. Windows PowerShell 5.1 has its own profile and stays plain. |
| cmd | Clink uses the same theme, and old prompts collapse to `❯`. |
| Windows Terminal | The table below. |

| Windows Terminal setting | Value | Why |
| :--- | :--- | :--- |
| Shared look (`profiles.defaults`) | MesloLGS NF 12, Dracula, 70% opacity with acrylic, padding 12 | One edit changes every profile, and new profiles match. A profile's own values are removed, because they would win. |
| `adjustIndistinguishableColors` | `never` | The default, `automatic`, shifts theme colours. |
| `historySize` | 30000 | The default is 9001 lines. |
| Tab colour of profiles that run `ssh` | Dracula purple | With one look everywhere, the tab shows that you're on another machine. |
| Command Prompt | Never starts as administrator | Use **Run as administrator** for the one time you need it. |
| Theme | Dark, translucent tab bar | Matches the windows. |
| Shift+Enter, bell, copy on select | See below | |

**What differs from p10k:** no instant prompt, no WSL badge, and only the
segments that make sense on Windows. The right-hand side moves to its own line
in a narrow window. Each prompt takes about 250 ms in PowerShell with the Oh
My Posh it was made with, 25.6.0. A newer one may read the theme differently:
`oh-my-posh print primary --config p10k-rainbow.omp.json` shows it first.

To change the look, edit `windows/p10k-rainbow.omp.json` and run the script
again. The icons are set one by one because MesloLGS NF has the older icon set.

## Windows Terminal

`shells.ps1` sets everything in this section except the OSC 52 default. To add
it by hand instead:

### Shift+Enter inside tmux

**Why:** Claude Code uses Shift+Enter for a new line. Windows Terminal 1.25
sends it through the kitty keyboard protocol, which works when Claude runs
straight in the terminal. tmux doesn't speak that protocol, and Windows
Terminal doesn't speak modifyOtherKeys, which is what tmux asks for, so inside
tmux Shift+Enter arrives as a plain Enter and sends the prompt. This binding
makes Windows Terminal always send `CSI 13;2u`, the Shift+Enter that tmux
understands and passes on to Claude and Neovim. zsh treats it as Enter
(`keybindings.zsh`), so a plain shell doesn't print junk. Without the binding,
Ctrl+J still gives a new line in Claude: tmux passes Ctrl+H/J/K/L through to
panes running Claude, Neovim or ssh.

In `settings.json` (Settings, then **Open JSON file** at the bottom left), add
an action and a key for it. Current versions keep actions and keys in two
arrays, joined by the `id`:

```json
"actions": [
    { "command": { "action": "sendInput", "input": "\u001b[13;2u" }, "id": "User.ShiftEnterCsiU", "name": "Send Shift+Enter (CSI u)" }
],
"keybindings": [
    { "keys": "shift+enter", "id": "User.ShiftEnterCsiU" }
]
```

Add the two entries to the arrays already in the file rather than adding new
arrays. In the settings UI: **Actions**, **Add new**, action **Send input**,
then set the input and assign Shift+Enter. The input has to contain the
escape character, which is easier to get right in JSON (`\u001b`); if the UI
saves it differently, check the JSON afterwards.

Side effect: programs that don't understand `CSI 13;2u` (a shell on a machine
without these dotfiles, `cat`) show `[13;2u` for Shift+Enter. Plain Enter is
unchanged.

### Bell

```json
"bellStyle": "all"
```

On the WSL profile and every SSH profile (or once in `profiles.defaults`).
**Why:** Claude rings the terminal bell when it needs you, tmux passes it on,
and `all` turns it into a sound plus a flashing taskbar button, so you notice
it from another window. The other values are `audible`, `window`, `taskbar`
and `none`.

### Copy

- `"copyOnSelect": true` (global, under **Interaction**): selecting text copies
  it. Usually already on.
- OSC 52 is on by default (`compatibility.allowOSC52` in a profile turns it
  off). **Why it matters:** tmux copies through OSC 52 (`set-clipboard on`), so
  a copy inside tmux, on this PC or on a server over SSH, lands in the Windows
  clipboard. Since 1.25 Windows Terminal accepts it only while its window has
  focus.

### Check that it works

1. **Shift+Enter outside tmux:** run `cat -v`, press Shift+Enter. With the
   binding it prints `^[[13;2u`. Ctrl+C to quit.
2. **Shift+Enter inside tmux:** start `t`, open `nvim`, go into insert mode,
   press Ctrl+V then Shift+Enter. It inserts `<S-CR>`; a bare line break
   means tmux got a plain Enter. Then try it in `claude`: Shift+Enter should
   start a new line instead of sending.
3. **OSC 52:** in tmux (and again on a server over SSH) run

   ```sh
   printf '\e]52;c;%s\a' "$(printf hi | base64)"
   ```

   and paste in any Windows app: you get `hi`. If not, check
   `tmux show -s set-clipboard` says `on`.
4. **Bell:** `printf '\a'` in another tab: the taskbar button flashes and it
   sounds.

## Files between Windows and WSL

| Job | Use |
| :--- | :--- |
| Glance at a file from Explorer | PowerToys Peek (Space) or Explorer's preview pane |
| Edit a file or folder from Explorer | "Edit in Neovim (WSL)" in the right-click menu |
| GUI editing, diffs, debugging | VS Code with the WSL extension |
| From WSL to Windows | `gx` in Neovim, `winopen`, `reveal` |

### "Edit in Neovim (WSL)"

`explorer-menu.ps1` adds a right-click entry on files, folders and folder
backgrounds that runs Neovim in WSL on that path. It writes only under
`HKCU:\Software\Classes`, so no admin rights. On Windows 11 it's under **Show
more options** (or Shift+right-click).

The entry runs `wsl.exe` directly, and Windows opens console programs in the
default terminal app. So in Windows Terminal set **Settings**, **Startup**,
**Default terminal application** to **Windows Terminal**; otherwise it opens
in the old console window. It uses the look of Windows Terminal's default
profile settings (**Defaults** in the profile list), not the distro's own
profile. **Why not `wt.exe` in the command:** Windows Terminal splits its
command line at every `;` and expands `%VARS%`, and a path from Explorer
can't be escaped, so a file named `x;calc` would have started a program.
`wsl.exe` passes the path through untouched.

Run it in Windows PowerShell from wherever the repo is reachable, for example
`\\wsl.localhost\<distro>\home\<you>\.local\share\chezmoi\windows\`:

```powershell
# See what it would change, without changing anything
powershell -ExecutionPolicy Bypass -File .\explorer-menu.ps1 -WhatIf
# Add it (-Distro defaults to Debian)
powershell -ExecutionPolicy Bypass -File .\explorer-menu.ps1 -Distro Debian
# Take it out again
powershell -ExecutionPolicy Bypass -File .\explorer-menu.ps1 -Remove
```

It asks WSL for your home folder, so apply the dotfiles in WSL first: the
entry runs `~/.local/bin/nvim-win`, which turns the Windows path into a WSL
one, opens a folder as `nvim .` or a file in Neovim, and sets up the PATH
itself (`wsl.exe -e` runs no shell startup files). Run the script again after
renaming the distro.

### From WSL to Windows

- `gx` in Neovim (and `:Open`): opens the link or file under the cursor in
  its Windows app. On WSL the dotfiles replace Neovim's opener
  (`nvim/lua/config/wsl.lua`): local paths are converted with `wslpath -w`
  before they go to `explorer.exe`, and Explorer's exit code 1 isn't reported
  as an error.
- `winopen [path]`: a file in its default Windows app, a folder in Explorer.
  Default: the current folder.
- `reveal [path]`: opens Explorer with the file selected.

### VS Code

Use it for what a GUI does better: side-by-side diffs and merge conflicts,
debugging, notebooks, or a quick look around a repo with its LSP. From WSL,
`code .` opens a window whose extensions and terminal run inside WSL; that's
the normal way in.

To open a `\\wsl.localhost\...` path from the Windows side, add to VS Code's
user `settings.json`:

```json
"security.allowedUNCHosts": ["wsl.localhost"]
```

**Why:** VS Code refuses UNC paths from hosts that aren't on this list. Once
it opens, it offers **Reopen Folder in WSL**, which you want, so the
extensions run on the Linux side. Its own Windows 11 "Open with Code" menu
entry has broken in several releases; the Neovim entry above doesn't depend
on it.

### PowerToys: Peek and the preview pane

Both are already on in PowerToys. Peek: select a file in Explorer and press
Space; Enter opens it in its default app, Esc closes. The preview pane:
Explorer, **View**, **Preview pane** (Alt+P).

Settings worth checking:

- **Peek**, **Always run without elevation, even when PowerToys is
  elevated**: on. It's the fix PowerToys gives for network shares, and
  `\\wsl.localhost` is one.
- **Peek** and **File Explorer add-ons**, section **Source code files
  (Monaco)**: **Wrap text** on (long lines in logs and Markdown), **Maximum
  file size to preview** (Peek's default is 10,240 KB; lower it if big logs
  make it slow), and **Font size** to taste.
- **File Explorer add-ons**, **Markdown**, **Show local images**: off by
  default; turn it on to see a README's images.
- If the preview pane stays empty: Explorer **Options**, **View**, tick **Show
  preview handlers in preview pane**.

Whether either works on files under `\\wsl.localhost` isn't documented; try
Space on a file there once.

**Optional upgrade:** PowerToys 0.97.2 to 0.102.3290.0 adds a plain-text
preview for files with unknown extensions and a read-only SQLite preview. Get
it from github.com/microsoft/PowerToys/releases or with
`winget upgrade Microsoft.PowerToys`.

## Retiring WezTerm

Windows Terminal is the terminal on every PC. Reasons:

- WezTerm with WSL doesn't get Shift+Enter: on Windows its win32 input mode
  wins over the other key encodings, and the ConPTY it ships predates the
  kitty keyboard protocol. ConPTY also strips undercurl there. The way around
  it (an SSH domain into a WezTerm inside WSL) needs a matching WezTerm build
  in WSL, which Debian doesn't package.
- Its last stable release is from February 2024; only nightlies are current.
- Windows Terminal has a settings UI, regular releases, the kitty protocol
  (Shift+Enter for Claude outside tmux), OSC 52, undercurl and true colour.
  The one gap, Shift+Enter inside tmux, is the binding above.
- tmux does the multiplexing everywhere, servers included, so WezTerm's own
  multiplexer isn't needed.

Nothing in this repo configures WezTerm. Before uninstalling it, look for
anything else that starts it, or what it opens will stop opening:

```powershell
# Keys that mention WezTerm: a command, or the icon of a file type it opens
reg query HKCU\Software\Classes /s /f wezterm /d
```

An older setup may have made WezTerm the default app for text and code
files: a `NvimWSL` file type that runs a `nvim-open.ps1` launcher. If its
install script is still around, `-Uninstall` puts the file types back to the
Windows defaults; otherwise delete the `NvimWSL` key and the extension keys
that point to it. "Edit in Neovim (WSL)" above replaces it from the
right-click menu, so add that first.

Then uninstall WezTerm (`winget uninstall wez.wezterm`, or Settings, Apps) or
just leave it unused. Its config is `~/.wezterm.lua` or
`~/.config/wezterm/wezterm.lua` on Windows; it can go too.
