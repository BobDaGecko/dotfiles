---
name: dotfiles
description: Answers questions about the owner's own dotfiles (chezmoi, zsh, tmux, Neovim/LazyVim, mise tools, claude-session) from the files on this machine, with file:line, and helps the owner use or change them safely.
when_to_use: >-
  "how do I … in tmux / zsh / Neovim", "what does this alias / key / tool do",
  "which key splits a pane", "is there an alias for …", "what's the tmux prefix",
  "how do I get back to my Claude session", "what's installed here",
  "why does my shell print …", "add an alias / key / tool to my dotfiles".
allowed-tools: Bash(dots) Bash(dots *) Bash(claude-session --help) Bash(chezmoi source-path) Bash(chezmoi source-path *)
---

# The owner's dotfiles

A public chezmoi repo applied to every PC (WSL) and server. Every alias,
function, key binding and tool carries a one-line note where it's defined, and
`dots` reads those notes from the applied files, so answer from it and from
the repo, not from memory.

## Find the answer

1. Run `dots --plain WORDS` with the Bash tool (no WORDS lists everything).
   Each line is name or keys, note, and the applied file:line. A word matches
   when it's part of the name or starts a word of the note. `dots` is a script
   in `~/.local/bin`; if it isn't on the PATH, use `~/.local/bin/dots`.
2. When it fits the question, also run `dots tools` (each tool, its locked
   version, what it replaces, installed here or not) or `dots doctor`
   (read-only checks of this machine, each warn with its fix).
3. For how things fit together, read the repo's docs. `chezmoi source-path`
   prints the repo's `home/` folder (chezmoi's source root, because
   `.chezmoiroot` is `home`), so the repo root is its parent folder;
   `git -C "$(chezmoi source-path)" rev-parse --show-toplevel` prints it. Read
   `README.md`, `docs/USAGE.md` (a day's workflow), the other `docs/*.md`, and
   `windows/terminal.md` there. `chezmoi source-path ~/.zshrc` gives the
   source file behind an applied one.
4. `dots` doesn't list programs' own keys: LazyVim's are behind `<leader>sk`
   (leader is Space), tmux's behind `prefix ?`.

## Answer

- Give the exact keys or command first, then where it's defined: the applied
  file:line from `dots`, and the source path in the repo when a change is next.
- The tmux prefix is Ctrl+Space on PCs and Ctrl+B on servers; say which one
  you mean, or both.
- Aliases and the zsh functions in `aliases.zsh` (`t`, `cs`, `clc`, …) exist
  only in the owner's interactive shells. Your Bash tool gets none of them,
  by design (agents must see plain `ls`, `cat`, `cd`). Explain them; the owner
  runs them.
- If a tool or setting is missing on this machine, say what `dots doctor`
  reports and quote its fix for the owner to run.

## What you run

This skill explains, diagnoses and proposes. Run only commands that read:
`dots` (any form), `claude-session --help`, `chezmoi source-path`,
`chezmoi status`, `chezmoi diff`, `mise ls`, `tmux -V`, and `git status`,
`git diff`, `git log` in the repo.

Leave everything that changes state to the owner, and say what to type:

- `claude-session` / `cs` (besides `--help`): it switches the owner's
  terminal to a tmux session and starts a Claude with Remote Control on.
- Anything that starts, attaches to, or ends tmux sessions (`tmux` commands,
  `t`, `tk`, `sesh`), and `winopen`, `reveal`, `nvim-win`, `with-secrets`.
- `chezmoi apply`, `update`, `init`, `add`, `re-add`, `edit`; `mise install`,
  `use`, `upgrade`, `lock`; `sudo`; anything on a server (no SSH).

## Change something

- Propose the change as a diff against the repo (under `chezmoi
  source-path`). Edit repo files only when the owner asks you to, and never
  the applied files in `~`: chezmoi would overwrite them.
- Keep the notes rule, or CI (`tests/checks/60-notes.sh`) fails: a same-line
  `# note` on each zsh `alias`, function and `bindkey` line; `bind -N "note"`
  in tmux; `desc` on each Neovim mapping; `# replaces X: note` (or `# note`)
  beside each mise tool. Notes say what it does for the owner, in under ~60
  characters.
- A change reaches a machine only through a commit the owner has read and a
  `chezmoi apply` the owner runs. Commit only when the owner asks for that
  commit; each push needs its own yes.
- The repo is public: no hostnames, IPs, usernames, emails, tokens or
  Windows user names in any file. Don't print `chezmoi data`,
  `~/.claude/.credentials.json`, or anything from `rbw` or `bws`.
