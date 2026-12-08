#!/bin/bash
# Moves the pinned zsh code in home/.chezmoiexternal.toml to the newest commits
# and prints a link to each change, to read before committing.
set -euo pipefail

FILE="$(dirname "$0")/../home/.chezmoiexternal.toml"
PIN='https://github\.com/([^/]+/[^/]+)/archive/([0-9a-f]{40})\.tar\.gz'

grep -oE "$PIN" "$FILE" | sed -E "s#$PIN#\1 \2#" | while read -r repo old; do
  new=$(git ls-remote "https://github.com/$repo" HEAD | cut -f1)
  [ -n "$new" ] || { echo "$repo: could not read the newest commit" >&2; exit 1; }
  if [ "$new" = "$old" ]; then
    echo "$repo: up to date"
  else
    sed -i "s#$old#$new#" "$FILE"
    echo "$repo: https://github.com/$repo/compare/${old:0:12}...${new:0:12}"
  fi
done
