# shellcheck shell=bash disable=SC2016 # the quoted code expands in the test home
# Sourced by tests/ci.sh and tests/local-checks.sh.
# Loads ~/.config/tmux/tmux.conf into a private tmux server (never the user's
# own) and checks the settings that differ between PC and server.

# tmux_x COMMANDS: runs tmux on a private socket named after this run
tmux_sock="dotfiles-check-$$"
tmux_x() {
  as_user "tmux -L $tmux_sock -f /dev/null $1" 2>&1 || true
}
tmux_state='show-options -g \; show-options -s \; show-options -gw \; list-keys'

check "tmux.conf loads without errors" "exit 0" \
  "$(tmux_x 'start-server \; source-file ~/.config/tmux/tmux.conf; echo "exit $?"')"

# A session keeps the server up for the checks below
tmux_x 'new-session -d \; source-file ~/.config/tmux/tmux.conf' > /dev/null
first=$(tmux_x "$tmux_state")
tmux_x 'source-file ~/.config/tmux/tmux.conf' > /dev/null
check "loading tmux.conf again changes no option or key" "$first" "$(tmux_x "$tmux_state")"
check "tmux.conf adds two terminal-features, even loaded twice" "2" \
  "$(tmux_x 'show-options -s terminal-features' | grep -c -e 'RGB:usstyle:extkeys' -e 'tmux\*:extkeys' || true)"
check "default-terminal is tmux-256color" "tmux-256color" "$(tmux_x 'show-options -gv default-terminal')"
check "the status line runs no shell commands" "" \
  "$(tmux_x 'show-options -gv status-left \; show-options -gv status-right' | grep -F '#(' || true)"

# Ctrl+H/J/K/L go to the program in these panes: ssh, mosh, a process named
# claude or after a Claude version, and panes marked for Claude or Neovim.
# Each fake is sleep under another name.
check "Ctrl+H/J/K/L use the pass-through test" "4" \
  "$(tmux_x 'list-keys -T root' | grep -cE ' C-[hjkl] +if-shell -F "#\{E:@pass-ctrl-hjkl\}"' || true)"
check "Ctrl+H/J/K/L pass through to ssh, mosh, Claude and Neovim only" \
  "ssh=1 mosh-client=1 claude=1 2.1.341-6bd0a1e=1 sleep=0 claude-marked=1 vim-marked=1 vim-left=0" \
  "$(as_user "rm -rf ~/hjkl; mkdir ~/hjkl
    t() { tmux -L $tmux_sock \"\$@\"; }
    for n in ssh mosh-client claude 2.1.341-6bd0a1e sleep; do
      ln -s \"\$(command -v sleep)\" ~/hjkl/\$n
      echo \"\$n \$(t new-window -dP -F '#{pane_id}' -- ~/hjkl/\$n 60)\" >> ~/hjkl/panes
    done
    for m in claude-marked:@pane-is-claude:1 vim-marked:@pane-is-vim:1 vim-left:@pane-is-vim:0; do
      id=\$(t new-window -dP -F '#{pane_id}' -- ~/hjkl/sleep 60)
      t set -p -t \"\$id\" \"\$(echo \$m | cut -d: -f2)\" \"\$(echo \$m | cut -d: -f3)\"
      echo \"\${m%%:*} \$id\" >> ~/hjkl/panes
    done
    sleep 1
    while read -r n id; do
      printf '%s=%s ' \$n \"\$(t display -p -t \"\$id\" '#{E:@pass-ctrl-hjkl}')\"
    done < ~/hjkl/panes | sed 's/ \$//'
    rm -rf ~/hjkl" 2>&1 || true)"

if [ "$MACHINE" = server ]; then
  check "tmux prefix is Ctrl+B" "C-b" "$(tmux_x 'show-options -gv prefix')"
  check "tmux history-limit is 10000" "10000" "$(tmux_x 'show-options -gv history-limit')"
  check "tmux has no F12 toggle" "0" "$(tmux_x 'list-keys -T root' | grep -c ' F12 ' || true)"
  check "tmux status shows the server name" "yes" \
    "$(tmux_x 'show-options -gv status-left' | grep -q ' shown-name ' && echo yes)"
else
  check "tmux prefix is Ctrl+Space" "C-Space" "$(tmux_x 'show-options -gv prefix')"
  check "tmux history-limit is 50000" "50000" "$(tmux_x 'show-options -gv history-limit')"
  check "tmux F12 turns the keys off and on" "root off" \
    "$(tmux_x 'list-keys -T root F12 \; list-keys -T off F12' | awk '{ printf "%s%s", sep, $3; sep = " " }')"
fi

tmux_x 'kill-server' > /dev/null

# Neovim in a tmux pane tells tmux it's there (smart-splits.nvim's backend).
# Needs the plugins, which exist only after a real install (CI).
if as_user '[ -d ~/.local/share/nvim/lazy/smart-splits.nvim ] && command -v nvim' > /dev/null 2>&1; then
  check "Neovim in tmux sets @pane-is-vim" "1" \
    "$(as_user "tmux -L $tmux_sock new-session -d -x 120 -y 30 nvim
      for _ in \$(seq 100); do
        v=\$(tmux -L $tmux_sock show-options -p -qv @pane-is-vim)
        [ \"\$v\" = 1 ] && break
        sleep 0.1
      done
      echo \"\$v\"
      tmux -L $tmux_sock kill-server" 2>&1 || true)"
else
  check "Neovim in tmux: not checked, the Neovim plugins aren't installed here" "" ""
fi

# A server account without sudo and without tmux: a warning, not a failed apply.
# pkg_run SUDO_EXIT MISSING...: runs the rendered script with stub sudo and dpkg-query
pkg_run() {
  as_user "rm -rf ~/pkg; mkdir -p ~/pkg/bin
    src=~/.local/share/chezmoi; [ -d \"\$src/home\" ] || src='$REPO'
    chezmoi execute-template --source \"\$src\" \\
      < \"\$src/home/run_onchange_before_10-install-server-packages.sh.tmpl\" > ~/pkg/script.sh
    printf '#!/bin/sh\\necho \"\$*\" >> ~/pkg/sudo.log\\nexit $1\\n' > ~/pkg/bin/sudo
    printf '#!/bin/sh\\nfor p; do :; done\\ncase \" ${*:2} \" in *\" \$p \"*) ;; *) printf installed ;; esac\\n' > ~/pkg/bin/dpkg-query
    chmod +x ~/pkg/bin/*
    PATH=~/pkg/bin:\$PATH bash ~/pkg/script.sh > ~/pkg/out 2>&1
    printf 'exit %s' \$?
    grep -q 'ask an admin to install tmux' ~/pkg/out && printf ', warned'
    grep -h 'apt-get install' ~/pkg/sudo.log 2> /dev/null | sed 's/.*--no-install-recommends/, installs/'
    rm -rf ~/pkg" 2>&1 || true
}
if [ "$MACHINE" = server ]; then
  check "server packages: no tmux, no sudo: warns and succeeds" "exit 0, warned" "$(pkg_run 1 tmux)"
  check "server packages: no tmux, sudo works: installs it" "exit 0, installs tmux" "$(pkg_run 0 tmux)"
  check "server packages: sudo needed anyway: tmux comes along" "exit 0, installs zsh tmux" "$(pkg_run 0 zsh tmux)"
  check "server packages: all there: no sudo" "exit 0" "$(pkg_run 1)"
fi
