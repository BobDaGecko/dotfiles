#!/bin/bash
# Renders this checkout into a throwaway home, without running its scripts,
# so the files can be tried on a PC without root and without touching ~.
#
# usage: tests/sandbox.sh pc|server DIR
#
# Then run things with its environment, e.g.
#   ( . DIR/sandbox.env; zsh -c 'source ~/.zshrc; type ls' < /dev/null )
# sandbox.env sets HOME=DIR but keeps mise, Rust and Cargo pointed at your real
# installs with auto-install off, so a shim never downloads or hangs.
# SANDBOX_MISE_DATA_DIR points mise at another data folder (e.g. a test install).
# Set SANDBOX_WSL=true to render the WSL-only parts.
set -euo pipefail

machine="$1"
dir="$2"
repo="$(cd "$(dirname "$0")/.." && pwd)"

case "$machine" in
  pc) is_server=false; server_name="" ;;
  server) is_server=true; server_name="shown-name" ;;
  *) echo "usage: $0 pc|server DIR" >&2; exit 2 ;;
esac

# chezmoi apply --force overwrites what's there: only an empty folder or an
# earlier sandbox (which has sandbox.env) may be used, never a real home.
real_home="$(cd ~ && pwd -P)"
if [ -e "$dir" ]; then
  if [ "$(cd "$dir" && pwd -P)" = "$real_home" ]; then
    echo "refusing to use your home folder as a sandbox" >&2; exit 2
  fi
  if [ -n "$(ls -A "$dir")" ] && [ ! -f "$dir/sandbox.env" ]; then
    echo "refusing: $dir isn't empty and isn't an earlier sandbox" >&2; exit 2
  fi
fi

mkdir -p "$dir/.config/chezmoi"
cat > "$dir/.config/chezmoi/chezmoi.toml" <<EOF
[data]
    name = "n"
    email = "e@example.invalid"
    is_server = $is_server
    server_name = "$server_name"
    server_secrets = false
    bw_email = ""
    bws_dev_project_id = ""
    is_wsl = ${SANDBOX_WSL:-false}
EOF

cat > "$dir/sandbox.env" <<EOF
export HOME="$dir"
export MISE_DATA_DIR="${SANDBOX_MISE_DATA_DIR:-$HOME/.local/share/mise}"
export MISE_CACHE_DIR="$dir/.cache/mise"
export MISE_AUTO_INSTALL=false
export MISE_NOT_FOUND_AUTO_INSTALL=false
export RUSTUP_HOME="${RUSTUP_HOME:-$HOME/.rustup}"
export CARGO_HOME="${CARGO_HOME:-$HOME/.cargo}"
EOF

chezmoi apply --force \
  --source "$repo" \
  --destination "$dir" \
  --config "$dir/.config/chezmoi/chezmoi.toml" \
  --cache "$dir/.cache/chezmoi" \
  --persistent-state "$dir/.config/chezmoi/chezmoistate.boltdb" \
  --exclude scripts
