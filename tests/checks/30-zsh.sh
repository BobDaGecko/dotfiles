# shellcheck shell=bash disable=SC2016 # the quoted zsh code expands in the test home
# Sourced by tests/ci.sh and tests/local-checks.sh.
# Agent shells (Claude Code: a non-interactive zsh, or CLAUDECODE=1) get plain
# commands; people's shells get the aliases, functions and keys.

# zsh_i ENV CODE: CODE's output from an interactive zsh started with `env ENV`.
# script gives zsh a terminal; startup messages are checked separately below.
zsh_i() {
  local code
  code=$(printf '%q' "{ $2; } > ~/.zsh-check.out 2>&1")
  as_user "printf '%s\n' $code > ~/.zsh-check; rm -f ~/.zsh-check.out
    env $1 script -qec 'zsh -i ~/.zsh-check' /dev/null > /dev/null 2>&1
    cat ~/.zsh-check.out; rm -f ~/.zsh-check ~/.zsh-check.out" || true
}

# Prints each of these that is an alias or a function
plain='for c in ls cat cd du df vim; do [[ $(whence -w $c) == *(alias|function) ]] && print $c; done; true'

check "non-interactive zsh: no aliases" "0" \
  "$(as_user 'env -u CLAUDECODE zsh -c "source ~/.zshrc > /dev/null 2>&1; alias | wc -l"' || true)"
check "non-interactive zsh: ls cat cd du df vim are plain commands" "" \
  "$(as_user "env -u CLAUDECODE zsh -c 'source ~/.zshrc > /dev/null 2>&1; $plain'" || true)"
check "interactive zsh with CLAUDECODE=1: no aliases" "0" "$(zsh_i CLAUDECODE=1 'alias | wc -l')"
check "interactive zsh with CLAUDECODE=1: ls cat cd du df vim are plain commands" "" \
  "$(zsh_i CLAUDECODE=1 "$plain")"

# Prints each function named like a program or builtin. Allowed, because each
# only passes through: compadd (fzf-tab; runs only while completing, which
# agents never do) and mise (activation; runs the real mise except for
# `mise shell`/`deactivate`, which need the shell).
wrappers='ok=(compadd mise); for f in ${(ko)functions}; do (( ${ok[(Ie)$f]} )) || [[ ! -f $commands[$f] && -z $builtins[$f] ]] || print -n "$f "; done; true'
check "non-interactive zsh: no function wraps a program or builtin" "" \
  "$(as_user "env -u CLAUDECODE zsh -c 'source ~/.zshrc > /dev/null 2>&1; $wrappers'" || true)"
check "interactive zsh with CLAUDECODE=1: no function wraps a program or builtin" "" \
  "$(zsh_i CLAUDECODE=1 "$wrappers")"

# Agent shells load other plugins (no zoxide), so a shared completion dump
# would be rebuilt at every switch between an agent shell and a person's.
dump=$(zsh_i '-u CLAUDECODE' 'print -r -- $ZSH_COMPDUMP')
dump_state="stat -c %y '$dump' && grep '^#omz fpath' '$dump'"
before=$(as_user "$dump_state" 2>&1 || true)
check "people's completion dump exists and has an fpath line" "yes" \
  "$([[ ${before##*$'\n'} == '#omz fpath: '?* ]] && echo yes)"
check "agent shells use their own completion dump" "different" \
  "$(zsh_i CLAUDECODE=1 "[[ \$ZSH_COMPDUMP != '$dump' ]] && echo different")"
as_user 'env -u CLAUDECODE zsh -c "source ~/.zshrc" > /dev/null 2>&1' || true
zsh_i '-u CLAUDECODE' 'true' > /dev/null
check "agent shells leave people's completion dump alone" "$before" "$(as_user "$dump_state" 2>&1 || true)"

if [ "$(zsh_i '-u CLAUDECODE' '(( $+commands[eza] )) && echo yes')" = yes ]; then
  check "interactive zsh: ls is an alias" "ls: alias" "$(zsh_i '-u CLAUDECODE' 'whence -w ls')"
else
  check "interactive zsh: ls alias not checked, eza isn't installed" "" ""
fi
check "interactive zsh: t tl cs lzd exist" "t: function tl: alias cs: alias lzd: alias" \
  "$(zsh_i '-u CLAUDECODE' 'echo $(whence -w t tl cs lzd)')"
check "interactive zsh: ld is not an alias" "no" \
  "$(zsh_i '-u CLAUDECODE' '[[ $(whence -w ld) == *alias ]] && echo yes || echo no')"
check "interactive zsh: usage calls the real du" "yes" \
  "$(zsh_i '-u CLAUDECODE' '[[ $aliases[usage] == "command du "* ]] && echo yes')"
check "interactive zsh: Esc Esc runs the sudo plugin" '"^[^[" sudo-command-line 1' \
  "$(zsh_i '-u CLAUDECODE' 'echo $(bindkey "\e\e") ${+widgets[sudo-command-line]}')"
check "interactive zsh: Shift+Enter (CSI u) is Enter" '"^[[13;2u" accept-line' \
  "$(zsh_i '-u CLAUDECODE' 'bindkey "^[[13;2u"')"

for env in '-u CLAUDECODE' CLAUDECODE=1; do
  check "zsh starts without a message ($env)" "" \
    "$(as_user "env $env script -qec 'zsh -i -c exit > ~/zsh.out 2>&1' /dev/null; cat ~/zsh.out; rm -f ~/zsh.out" || true)"
done
