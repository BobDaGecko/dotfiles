#!/bin/bash
# Runs tests/checks/*.sh on this PC, without root, against a throwaway home
# made by tests/sandbox.sh. tests/ci.sh runs the same checks on a new Debian 13.
#
# usage: tests/local-checks.sh pc|server [DIR] [CHECK...]
#
# tmux must be on the PATH. Checks never touch ~ or your own tmux server.
# shellcheck disable=SC2034,SC2317,SC2329 # the sourced checks read MACHINE and REPO and call check and as_user
set -euo pipefail

MACHINE="$1"
REPO="$(cd "$(dirname "$0")/.." && pwd)"
SB="${2:-$(mktemp -d)}"
shift $(( $# < 2 ? $# : 2 ))
failed=0

check() {
  if [ "$2" = "$3" ]; then
    echo "ok   $1"
  else
    printf 'FAIL %s\n     expected: %s\n     got:      %s\n' "$1" "$2" "$3"
    failed=1
  fi
}

# Like tests/ci.sh: runs a script in the throwaway home
as_user() {
  ( # shellcheck source=/dev/null
    . "$SB/sandbox.env"; cd; TERM=xterm-256color bash -c "$1" < /dev/null )
}

"$REPO/tests/sandbox.sh" "$MACHINE" "$SB" > /dev/null
echo "sandbox: $SB"

if [ $# -gt 0 ]; then
  files=()
  for name in "$@"; do files+=("$REPO/tests/checks/$name.sh"); done
else
  files=("$REPO"/tests/checks/*.sh)
fi
for f in "${files[@]}"; do
  echo "== $(basename "$f" .sh)"
  # shellcheck source=/dev/null
  . "$f"
done

[ "$failed" = 0 ] && echo "All checks passed."
exit "$failed"
