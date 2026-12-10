# People only: Claude Code copies every alias and function from a
# non-interactive zsh into its agent shells (with CLAUDECODE=1), where
# ls=eza or cat=bat would change the output and flags that agents expect.
[[ -o interactive && -z $CLAUDECODE ]] || return

# Every alias, function and bindkey line ends with a short note: `dots` lists
# them, grouped by the section headers.

# ── Navigation ────────────────────────────────────────────────────────────────
alias ..="cd .."                 # up one folder
alias ...="cd ../.."             # up two folders
alias ....="cd ../../.."         # up three folders

# oh-my-zsh's `take` already does mkdir -p + cd; expose as mkcd too
alias mkcd="take"                # make a folder and go into it

# ── eza (ls replacement) ──────────────────────────────────────────────────────
# eza plugin (loaded first) adds ldot, lS, lT, lD — these override its ls/ll/la
if command -v eza &>/dev/null; then
  alias ls="eza --group-directories-first"                 # list, folders first
  alias l="eza -lh --group-directories-first --git"        # long list with git status
  alias ll="eza -lah --group-directories-first --git"      # long list incl. hidden files
  alias la="eza -a --group-directories-first"              # list incl. hidden files
  alias tree="eza --tree --group-directories-first"        # folder tree
  alias treeic="eza --tree --icons=always --group-directories-first" # folder tree with icons
fi

# ── bat (cat replacement) ─────────────────────────────────────────────────────
if command -v bat &>/dev/null; then
  alias cat="bat"                # show a file with highlighting
  alias catp="bat --plain"       # show a file, highlighted, no frame
fi

# ── fd (find replacement) ────────────────────────────────────────────────────
alias fda="fd --hidden"          # find files incl. hidden ones
alias fdg="fd --no-ignore"       # find files incl. git-ignored ones
alias fdall="fd --hidden --no-ignore" # find every file

# ── ripgrep ───────────────────────────────────────────────────────────────────
alias rgl="rg -l"                # files that contain a match
alias rga="rg --hidden --no-ignore" # search every file
alias rgc="rg --count"           # matches per file

# ── dust / duf (disk usage) ───────────────────────────────────────────────────
# Own names, not du/df: their flags differ (`du -sh` isn't `dust -sh`)
alias dus="dust"                 # folder sizes as a tree
alias dfs="duf"                  # free space per disk

# ── Editors ───────────────────────────────────────────────────────────────────
if command -v nvim &>/dev/null; then
  alias v="nvim"                 # Neovim
  alias vi="nvim"                # Neovim
  alias vim="nvim"               # Neovim
fi

# ── lazygit / lazydocker ──────────────────────────────────────────────────────
alias lg="lazygit"               # git TUI
alias lzd="lazydocker"           # Docker TUI (not ld: that's the linker)

# ── Git (custom / git-plugin overrides) ───────────────────────────────────────
# The git plugin handles most aliases; these are unique or intentionally differ.
# Log — gl overrides plugin's gl=git pull
alias gs="git status"            # git status
alias gl="git log --oneline --graph --decorate"       # history graph, this branch
alias gla="git log --oneline --graph --decorate --all" # history graph, all branches
alias glp="git log -p --follow"  # a file's history with diffs
alias gll="git log --stat --decorate" # history with changed files

# Staging — gap overrides plugin's gap=git apply
alias gap="git add -p"           # stage changes piece by piece

# Committing — differ from or conflict with git plugin equivalents
alias gc="git commit"            # commit
alias gcm="git commit -m"        # commit with a message
alias gca="git commit --amend"   # amend the last commit
alias gcane="git commit --amend --no-edit" # amend, keep the message
alias gcob="git checkout -b"     # new branch
alias gwip="git add --all && git commit -m 'wip'" # commit everything as wip
alias gunwip="git log -1 --format='%s' | grep -qx 'wip' && git reset HEAD~1" # undo a wip commit

# Remote (gpf comes from the git plugin: --force-with-lease --force-if-includes)
alias gpl="git pull"             # pull
alias gup="git pull --rebase"    # pull with rebase
alias gfa="git fetch --all --prune" # fetch all remotes, drop gone branches
alias gcl="git clone"            # clone
alias gcld="git clone --depth=1" # shallow clone

# Stash — gst overrides plugin's gst=git status
alias gst="git stash"            # stash changes

# Reset / misc — grst overrides plugin's grst=git restore --staged
alias grst="git restore"         # discard changes to files
alias grsth="git reset --hard"   # discard all changes
# gclean comes from the git plugin, which asks before deleting untracked files
alias gnuke="git reset --hard && git clean --interactive -d" # discard all, ask about untracked

# ── Docker / Self-Hosting ─────────────────────────────────────────────────────
alias dps="docker ps --format 'table {{.Names}}\t{{.Status}}\t{{.Ports}}'"   # running containers
alias dpsa="docker ps -a --format 'table {{.Names}}\t{{.Status}}\t{{.Ports}}'" # all containers
alias dco="docker compose"       # docker compose
alias dcup="docker compose up -d" # start the stack
alias dcdown="docker compose down" # stop the stack
alias dclogs="docker compose logs -f" # follow the stack's logs
alias dcb="docker compose build" # build the stack
alias dcr="docker compose restart" # restart the stack
alias dcp="docker compose pull"  # pull the stack's images
alias dce="docker compose exec"  # run a command in a service
alias dprune="docker system prune -a" # remove unused Docker data (asks)

# The ubuntu plugin makes `age` run `sudo apt`, hiding the encryption tool
unalias age 2>/dev/null

# ── System / Misc ─────────────────────────────────────────────────────────────
alias reload="source ~/.zshrc"   # reload the zsh config
alias path='echo $PATH | tr ":" "\n"' # PATH, one folder per line
alias ports="ss -tulanp"         # open ports and sockets
alias myip="curl -s ifconfig.me" # public IP address
alias myips="ip -br a"           # local IP addresses
alias usage="command du -sh ./* | sort -h" # size of each item here
alias now="date '+%Y-%m-%d %H:%M:%S'" # date and time

# ── tmux & Claude ─────────────────────────────────────────────────────────────
t() { # attach or create a tmux session (default: folder name)
  local name=${1:-${PWD:t}}
  name=${${name:-root}//[.:]/_}   # tmux would turn . and : into _ itself
  if [[ -n $TMUX ]]; then         # switch rather than nest a tmux in a pane
    tmux has-session -t "=$name" 2>/dev/null || tmux new-session -ds "$name" -c "$PWD"
    tmux switch-client -t "=$name"
  else
    tmux new-session -As "$name" -c "$PWD"
  fi
}
alias ta="tmux attach -t"        # attach to a tmux session
alias tl="tmux list-sessions"    # list tmux sessions
alias tk="tmux kill-session -t"  # end a tmux session
tf() { # pick a tmux session with fzf
  local name
  name=$(tmux list-sessions -F '#S' 2>/dev/null | fzf --height 40% --reverse --prompt 'session > ') || return
  t "$name"
}
if command -v sesh &>/dev/null; then
  s() { # pick a folder or session with sesh
    local pick
    pick=$(sesh list -i | fzf --ansi --height 40% --reverse --prompt 'sesh > ') || return
    sesh connect "$pick"
  }
fi
alias cs="claude-session"        # Claude in a tmux session for this folder
alias clc="claude --continue"    # continue this folder's last Claude chat
alias clr="claude --resume"      # pick a Claude chat to resume

# ── Windows (WSL) ─────────────────────────────────────────────────────────────
# explorer.exe needs a Windows path and always exits 1, so convert and ignore it
if command -v wslpath &>/dev/null; then
  winopen() { # open in Windows: file in its app, folder in Explorer
    local p=${1:-.}
    [[ -e $p ]] || { print -u2 "winopen: $p: no such file or folder"; return 1; }
    explorer.exe "$(wslpath -w "${p:A}")"
    return 0
  }
  reveal() { # show a file selected in Windows Explorer
    local p=${1:-.}
    [[ -e $p ]] || { print -u2 "reveal: $p: no such file or folder"; return 1; }
    # Two arguments: WSL quotes one with spaces whole, and Explorer then ignores /select
    explorer.exe /select, "$(wslpath -w "${p:A}")"
    return 0
  }
fi

# ── Alias Browser (Alt+A) ─────────────────────────────────────────────────────
function _fzf_alias_widget() { # fuzzy-find an alias and put it on the line
  local selected
  selected=$(alias | sort | fzf \
    --height 70% --reverse --border \
    --preview 'echo {} | sed -E "s/^[^=]+=//; s/^\x27//; s/\x27$//"' \
    --preview-window=right:50%:wrap \
    --prompt="alias > " \
    --query="$LBUFFER" 2>/dev/null) || return
  LBUFFER="${selected%%=*}"
  zle reset-prompt
}
zle -N _fzf_alias_widget


# ── Skills.sh alias for agentic AI skills Browser ─────────────────────────────────────────────────────
alias skills="npx skills"        # browse and install agent skills
