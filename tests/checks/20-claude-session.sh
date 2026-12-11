# shellcheck shell=bash disable=SC2016 # the quoted code expands in the test home
# Sourced by tests/ci.sh and tests/local-checks.sh.
# ~/.local/bin/claude-session against a stub claude, on a private tmux server
# (TMUX_TMPDIR), never the user's own.

# The stub records its folder and arguments, then stays running like Claude.
# With ~/cs-test/no-conversation, --continue fails at once like Claude's does.
# In a folder named quits it exits at once, before logging anything, like a
# Claude that can't start. It saves the Claude-ish part of its
# environment to ~/cs-test/claude.env.
as_user '
  rm -rf ~/cs-test
  mkdir -p ~/cs-test/bin ~/cs-test/demo ~/cs-test/other ~/cs-test/new.folder
  # A socket path must fit in 107 bytes; a long test home (on a PC) uses one in /tmp
  socket_dir=~/cs-test/tmux
  if [ ${#socket_dir} -gt 80 ]; then socket_dir=$(mktemp -d); fi
  mkdir -p "$socket_dir"
  echo "$socket_dir" > ~/cs-test/socket-dir
  cat > ~/cs-test/bin/claude <<"EOF"
#!/bin/sh
[ "$(basename "$PWD")" != quits ] || exit 0
echo "$(basename "$PWD") $*" >> "$HOME/cs-test/claude.log"
env | grep -E "^(CLAUDE|GIT_EDITOR|ANTHROPIC_BASE_URL)" >> "$HOME/cs-test/claude.env"
if [ -e "$HOME/cs-test/no-conversation" ] && [ "$1" = --continue ]; then exit 1; fi
exec sleep 300
EOF
  chmod +x ~/cs-test/bin/claude
  touch ~/cs-test/claude.log
' || true

# cs CODE: runs CODE with the stub first on the PATH and cs=claude-session.
# claude_lines N waits up to 5 s for the stub to have run N times in all.
cs() {
  as_user 'export TMUX_TMPDIR="$(cat ~/cs-test/socket-dir)" PATH="$HOME/cs-test/bin:$PATH"
    unset TMUX TMUX_PANE CLAUDE_SESSION_RC GIT_EDITOR ANTHROPIC_BASE_URL
    # As a person runs it; local runs may come from an agent
    unset $(env | sed -n "s/^\(CLAUDE[A-Za-z0-9_]*\)=.*/\1/p")
    cs=~/.local/bin/claude-session
    claude_lines() {
      for _ in $(seq 50); do [ "$(wc -l < ~/cs-test/claude.log)" -ge "$1" ] && return; sleep 0.1; done
    }
    sessions() { tmux list-sessions -F "#{session_name}" 2> /dev/null | sort | xargs; }
    '"$1" 2>&1 || true
}

check "claude-session --help" "usage: claude-session [--detach | --switch] [NAME] [DIR]" "$(cs '$cs --help | head -n 1')"
check "claude-session --detach demo DIR creates cl-demo" "cl-demo" \
  "$(cs '$cs --detach demo ~/cs-test/demo; claude_lines 1; sessions')"
check "claude-session again: same session, same Claude" "cl-demo, 1 Claude" \
  "$(cs '$cs --detach demo ~/cs-test/demo; sleep 1; echo "$(sessions), $(wc -l < ~/cs-test/claude.log) Claude"')"
check "Claude runs in DIR with --continue --remote-control" "demo --continue --remote-control" \
  "$(cs 'cat ~/cs-test/claude.log')"
check "the Claude pane is marked for tmux.conf" "1" \
  "$(cs 'tmux show-options -p -qv -t =cl-demo: @pane-is-claude')"
check "CLAUDE_SESSION_RC=0 leaves Remote Control off" "other --continue" \
  "$(cs 'CLAUDE_SESSION_RC=0 $cs --detach other ~/cs-test/other; claude_lines 2; sed -n 2p ~/cs-test/claude.log')"
check "a second session for the same folder is refused" "exit 1: cl-demo cl-other" \
  "$(cs '$cs --detach again ~/cs-test/demo > /dev/null 2>&1; echo "exit $?: $(sessions)"')"
check "no conversation yet: Claude starts fresh, named after the folder" \
  "cl-new_folder: new.folder --continue --remote-control|new.folder --remote-control" \
  "$(cs 'touch ~/cs-test/no-conversation; cd ~/cs-test/new.folder && $cs --detach; claude_lines 4
    echo "$(sessions | tr " " "\n" | grep new): $(tail -n 2 ~/cs-test/claude.log | paste -sd "|")"')"

# Debian empties /tmp after 10 days: the socket goes, the server stays
check "a lost tmux socket comes back and the session is found" "socket, cl-demo cl-new_folder cl-other, 4 Claude" \
  "$(cs 'rm "$TMUX_TMPDIR/tmux-$(id -u)/default"; $cs --detach demo ~/cs-test/demo; sleep 1
    [ -S "$TMUX_TMPDIR/tmux-$(id -u)/default" ] && printf socket
    echo ", $(sessions), $(wc -l < ~/cs-test/claude.log) Claude"')"

check "when Claude exits, the pane is a shell and gets pane keys back" "marker=, shell" \
  "$(cs 'mkdir -p ~/cs-test/quits; $cs --detach quits ~/cs-test/quits; sleep 1.5
    printf "marker=%s" "$(tmux show-options -p -qv -t =cl-quits: @pane-is-claude)"
    case $(tmux display -p -t =cl-quits: "#{pane_current_command}") in claude | sleep | sh) ;; *) printf ", shell" ;; esac')"

# Same NAME, other folder (~/a/api and ~/b/api)
cs 'mkdir -p ~/cs-test/a/api ~/cs-test/b/api; $cs --detach api ~/cs-test/a/api' > /dev/null
check "cl-NAME of another folder: refused when the folder is given" "exit 1" \
  "$(cs '$cs --detach api ~/cs-test/b/api > /dev/null 2>&1; echo "exit $?"')"
check "cl-NAME of another folder: refused when NAME comes from the folder" "exit 1" \
  "$(cs 'cd ~/cs-test/b/api && $cs --detach > /dev/null 2>&1; echo "exit $?"')"
check "claude-session NAME alone reattaches from any folder" "exit 0" \
  "$(cs '$cs --detach api > /dev/null 2>&1; echo "exit $?"')"

# Never take over the owner's terminal
check "without a terminal: no attach, says so" "exit 0, said so" \
  "$(cs 'out=$($cs demo 2>&1); printf "exit %s" $?; case $out in *"not attaching"*) printf ", said so" ;; esac')"
check "run by an agent: no attach, says so" "exit 0, said so" \
  "$(cs 'out=$(CLAUDECODE=1 script -qec "$cs demo" /dev/null 2>&1); printf "exit %s" $?
    case $out in *"not attaching"*) printf ", said so" ;; esac')"

# prefix C, typed in a real client: names (taken from the folder's name) with
# quotes, $(), ; and #{} reach claude-session as they are, and nothing runs
prefix=C-Space
[ "$MACHINE" = pc ] || prefix=C-b
check "prefix C passes odd names and folders through as they are" \
  "cl-#{pane_id} cl-\$(id -u) cl-a\"b cl-it's cl-p'; touch pwned; ' cl-x;y | no pwned" \
  "$(cs 'rm -f ~/cs-test/no-conversation; mkdir -p ~/cs-test/odd; cd ~/cs-test/odd
    names=("it'"'"'s" "a\"b" "\$(id -u)" "x;y" "#{pane_id}" "p'"'"'; touch pwned; '"'"'")
    tmux new-session -d -s main -x 120 -y 30
    sleep 30 | script -qec "tmux attach -t main" /dev/null > /dev/null 2>&1 &
    for _ in $(seq 50); do client=$(tmux list-clients -F "#{client_name}"); [ -n "$client" ] && break; sleep 0.1; done
    for n in "${names[@]}"; do
      mkdir -p "$n"
      lines=$(wc -l < ~/cs-test/claude.log)
      tmux switch-client -c "$client" -t main \; new-window -t main -c "${PWD//#/##}/${n//#/##}" # -c expands #{}
      tmux send-keys -K -c "$client" '"$prefix"' C; sleep 0.3
      tmux send-keys -K -c "$client" Enter
      claude_lines $((lines + 1))
    done
    printf "%s | " "$(tmux list-sessions -F "#{session_name}" | grep -F -x -e "cl-it'"'"'s" -e "cl-a\"b" -e "cl-\$(id -u)" \
      -e "cl-x;y" -e "cl-#{pane_id}" -e "cl-p'"'"'; touch pwned; '"'"'" | LC_ALL=C sort | paste -sd " ")"
    find ~ -name pwned | grep -q . && echo pwned || echo "no pwned"')"

cs 'tmux kill-server' > /dev/null

# An agent that runs claude-session hands nothing of its own to the new server
rm_env='CLAUDECODE=1 CLAUDE_CODE_SESSION_ID=s CLAUDE_CODE_MESSAGING_TOKEN=t CLAUDE_PID=1 CLAUDE_CODE_ENTRYPOINT=e GIT_EDITOR=true ANTHROPIC_BASE_URL=http://127.0.0.1:9'
check "an agent's CLAUDE* variables reach neither Claude nor a new window" "claude: , window: " \
  "$(cs ': > ~/cs-test/claude.env; mkdir -p ~/cs-test/agent
    lines=$(wc -l < ~/cs-test/claude.log)
    env '"$rm_env"' $cs --detach agent ~/cs-test/agent; claude_lines $((lines + 1)); sleep 0.3
    tmux new-window -d -t =cl-agent: "env > ~/cs-test/window.env"; sleep 0.5
    printf "claude: %s, window: %s" "$(cat ~/cs-test/claude.env)" \
      "$(grep -E "^(CLAUDE|GIT_EDITOR|ANTHROPIC_BASE_URL)" ~/cs-test/window.env | paste -sd " ")"')"

cs 'tmux kill-server; case $TMUX_TMPDIR in "$HOME"/*) ;; *) rm -rf "$TMUX_TMPDIR" ;; esac' > /dev/null
