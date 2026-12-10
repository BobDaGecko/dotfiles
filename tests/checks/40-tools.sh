# shellcheck shell=bash disable=SC2016 # the quoted scripts expand in the test home
# Sourced by tests/ci.sh and tests/local-checks.sh.
# The terminal tools from mise, and git's pager with and without delta.

# In CI the shims are already on the PATH; locally the sandbox points
# MISE_DATA_DIR at a test install, so put its shims first.
shims='PATH="${MISE_DATA_DIR:-$HOME/.local/share/mise}/shims:$PATH"'

for tool in sesh btop dust duf delta; do
  check "$tool runs" "yes" "$(as_user "$shims; $tool --version >/dev/null 2>&1 && echo yes || echo no")"
done
if [ "$MACHINE" = pc ]; then pc_only=yes; else pc_only=no; fi
for tool in glow yazi hyperfine xh; do
  check "$tool runs only on a pc" "$pc_only" "$(as_user "$shims; $tool --version >/dev/null 2>&1 && echo yes || echo no")"
done

# Each git check below starts in a new repo with one commit and one unstaged
# change. git only pages on a terminal, so `tty CMD` runs CMD under `script`.
# LESS=FRX makes less exit on short output instead of waiting for q.
# `wrap DIR CMD...` puts a CMD in DIR that logs its name and arguments to
# $d/ran and runs the real one, so a check can see what git ran. A CMD that
# isn't installed gets no wrapper (CI's Debian image has no less).
# `nodelta` drops every PATH folder with a delta in it (the shims too), like a
# machine that hasn't run `mise install` yet. It's expanded inside `tty`, as
# WSL's PATH has spaces. `ran` prints the first program logged.
git_setup="$shims"'
d=$(mktemp -d); trap "rm -rf $d" EXIT; cd "$d"; git init -q
git -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m probe-commit
printf "a\n" > f; git add f; printf "b\n" >> f
export LESS=FRX
tty() { SHELL=/bin/sh timeout -k 2 20 script -qec "stty rows 40 cols 120; $1" /dev/null 2>&1 | tr -d "\r"; }
wrap() {
  w=$1; shift; mkdir -p "$w"
  for c; do
    real=$(command -v "$c") || continue
    printf "#!/bin/sh\necho \"\${0##*/} \$*\" >> \"%s\"\nexec \"%s\" \"\$@\"\n" "$d/ran" "$real" > "$w/$c"
    chmod +x "$w/$c"
  done
}
ran() { sed -n "1s/ *$//p" "$d/ran" 2>/dev/null | grep . || echo nothing; }
nodelta=$(printf %s "$PATH" | tr : "\n" | while read -r p; do [ -x "$p/delta" ] || printf %s: "$p"; done)
export nodelta
'

check "git log | cat works" "probe-commit" \
  "$(as_user "$git_setup"'git log -1 --format=%s | cat' || true)"

# The pager: delta when it's there, else less, else cat. "shown" means git's
# output reached the terminal (delta draws its file header with box lines).
if [ "$(as_user "$shims; command -v delta >/dev/null && echo yes")" = yes ]; then
  check "git pages through delta" "delta shown" \
    "$(as_user "$git_setup"'wrap "$d/w" delta less cat
      tty "PATH=$d/w:\$PATH git diff" < /dev/null | grep -q "─" && s=shown || s=lost; echo "$(ran) $s"')"
  # git refuses a diffFilter that changes the number of lines
  check "git add -p colours through delta" "delta --color-only shown" \
    "$(as_user "$git_setup"'wrap "$d/w" delta cat
      printf "q\n" | tty "PATH=$d/w:\$PATH git add -p" | grep -q "Stage this hunk" && s=shown || s=lost; echo "$(ran) $s"')"
else
  check "git through delta not checked, delta isn't installed" "" ""
fi
# Without less (CI's image) the same command must fall back to cat.
if [ "$(as_user "command -v less >/dev/null && echo yes")" = yes ]; then pager="less"; else pager="cat"; fi
check "git pages through $pager without delta" "$pager shown" \
  "$(as_user "$git_setup"'wrap "$d/w" less cat
    tty "PATH=$d/w:\$nodelta git log -1" < /dev/null | grep -q probe-commit && s=shown || s=lost; echo "$(ran) $s"')"
# Only git and cat on the PATH: no delta and no less (the Debian image has none)
check "git pages through cat without delta or less" "cat shown" \
  "$(as_user "$git_setup"'wrap "$d/w" cat; mkdir "$d/bin"; ln -s "$(command -v git)" "$d/bin/"
    tty "PATH=$d/w:$d/bin git log -1" < /dev/null | grep -q probe-commit && s=shown || s=lost; echo "$(ran) $s"')"
check "git add -p works through cat without delta" "cat shown" \
  "$(as_user "$git_setup"'wrap "$d/w" cat
    printf "q\n" | tty "PATH=$d/w:\$nodelta git add -p" | grep -q "Stage this hunk" && s=shown || s=lost; echo "$(ran) $s"')"
