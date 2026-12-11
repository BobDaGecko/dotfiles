# shellcheck shell=bash disable=SC2016,SC2088 # the quoted scripts (and ~) expand in the test home
# Sourced by tests/ci.sh and tests/local-checks.sh.
# ~/.local/bin/dots in the test home: the cheatsheet, its search, the tool
# list and doctor, all without a terminal (as agents and scripts run it), and
# the dotfiles skill for Claude.

# In CI the shims are already on the PATH; locally the sandbox may point
# MISE_DATA_DIR at a test install, so put its shims first.
shims='PATH="${MISE_DATA_DIR:-$HOME/.local/share/mise}/shims:$PATH"'

if [ "$MACHINE" = server ]; then dots_key="Ctrl+B r"; else dots_key="Ctrl+Space r"; fi
# sesh's version in the lock file, as `dots tools` should show it
dots_sesh=$(awk '/^\[\[tools\."aqua:joshmedeski\/sesh"\]\]/ { f = 1; next } f && /^version/ { gsub(/"/, "", $3); print $3; exit }' \
  "$REPO/home/dot_config/mise/mise.lock")

check "dots --help" "usage: dots [--plain] [--popup] [SEARCH...]" "$(as_user '~/.local/bin/dots --help | head -n 1' || true)"

# Each entry is a line "  NAME  note  file:line" under its group's heading
check "dots --plain lists t, cs, $dots_key and sesh under tools, exit 0" "t;cs;$dots_key;sesh;exit 0" \
  "$(as_user "out=\$(~/.local/bin/dots --plain 2>&1); rc=\$?
    for name in t cs '$dots_key'; do grep -q \"^  \$name  \" <<< \"\$out\" && printf '%s;' \"\$name\"; done
    awk '/^tools: / { tools = 1 } /^[^ ]/ && !/^tools: / { tools = 0 } tools && /^  sesh  /' <<< \"\$out\" | grep -q . && printf 'sesh;'
    echo \"exit \$rc\"" || true)"
check "dots --plain cs: only what matches" "cs:yes t:no" \
  "$(as_user 'out=$(~/.local/bin/dots --plain cs 2>&1)
    for name in cs t; do grep -q "^  $name  " <<< "$out" && printf "%s:yes " $name || printf "%s:no " $name; done' | sed 's/ $//' || true)"
check "dots tools shows sesh's locked version" "sesh $dots_sesh" \
  "$(as_user "$shims; ~/.local/bin/dots tools 2>&1 | awk '\$1 == \"sesh\" { print \$1, \$2 }'" || true)"

# One ok or warn line per check (server: + DISABLE_UPDATES), each warn
# followed by a fix line, nothing else, in under 10 s
if [ "$MACHINE" = server ]; then dots_checks=11; else dots_checks=10; fi
check "dots doctor: exit 0 or 1, $dots_checks checks, nothing else, under 10 s" \
  "exit ok, $dots_checks checks, 0 other lines" \
  "$(as_user "$shims"'; out=$(timeout -k 2 10 ~/.local/bin/dots doctor 2>&1); rc=$?
    case $rc in 0 | 1) rc=ok ;; esac
    echo "exit $rc, $(grep -cE "^(ok  |warn) " <<< "$out") checks, $(grep -cvE "^(ok  |warn |     fix: )" <<< "$out") other lines"' || true)"

check "dots with no terminal prints the list instead of waiting" "exit 0, t listed" \
  "$(as_user 'out=$(timeout -k 2 10 ~/.local/bin/dots 2>&1); rc=$?
    grep -q "^  t  " <<< "$out" && echo "exit $rc, t listed" || echo "exit $rc"' || true)"

# With a terminal it opens fzf; Esc closes it. script gives it the terminal.
# Esc goes every second: one sent before fzf has the terminal is thrown away
# when fzf switches it to raw mode, and on a busy machine that takes over 2 s.
if as_user "$shims; command -v fzf" > /dev/null 2>&1; then
  check "dots with a terminal opens fzf, and Esc closes it" "prompt, exit 0" \
    "$(as_user "$shims"'; (for _ in 1 2 3 4 5 6 7 8; do sleep 1; printf "\033"; done) |
      timeout -k 2 10 script -qec "stty rows 40 cols 160; ~/.local/bin/dots; echo dots-exit-\$?" /dev/null 2>&1 |
      tr -d "\r" | grep -ao "dots >\|dots-exit-[0-9]*" | LC_ALL=C sort -u | sed "s/dots >/prompt/; s/dots-exit-/exit /" | paste -sd, - | sed "s/,/, /"' || true)"
  # prefix / runs dots --popup in a popup, which closes when dots exits, so
  # Enter copies into tmux's buffer instead. Tried in a pane of a private server.
  check "dots --popup: Enter copies the keys into tmux's buffer" "$dots_key" \
    "$(as_user "$shims"'; T() { tmux -L dots-check-'"$$"' -f /dev/null "$@"; }
      T new-session -d -x 170 -y 40 "~/.local/bin/dots --popup; sleep 5"; sleep 1.5
      T send-keys "reload the tmux"; sleep 1; T send-keys Enter; sleep 1
      T show-buffer 2>&1; T kill-server' || true)"
else
  check "dots with a terminal: not checked, fzf isn't installed" "" ""
fi

check "the dotfiles skill is in ~/.claude/skills and starts with ---" "---" \
  "$(as_user 'head -n 1 ~/.claude/skills/dotfiles/SKILL.md 2>&1' || true)"
# ~/.claude holds Claude's login; applying the skill must not open it up
check "~/.claude stays private (700)" "700" "$(as_user 'stat -c %a ~/.claude 2>&1' || true)"
