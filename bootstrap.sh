#!/bin/bash
# Sets up a machine from these dotfiles. See the README for the command to run.
# Everything is inside main(), so a download that stops halfway runs nothing.
set -euo pipefail

REPO="https://github.com/bobdagecko/dotfiles"

# From each project's own list of release checksums
CHEZMOI_VERSION="2.70.4"
CHEZMOI_SHA256="7382f585d35647ebb492bd6345466e7f35564068b78285bb029cb2f35056ecf4"
MISE_VERSION="2026.10.19"
MISE_SHA256="3162760f40b6b5f706c60641e4ef5ee7322bc6c54f72fc26a7111b337aa18d9d"
RBW_VERSION="1.15.0"

usage() {
  cat <<'END'
usage: bootstrap.sh [options]

  --server       set up a headless Debian 13 server: no vault, no dev tools
  --name NAME    server: show NAME in the prompt instead of the hostname
  --secrets      server: also install bws and with-secrets for root
  --preview      show what would change, and change nothing
  --no-rbw       PC: skip the Bitwarden vault (rbw) and its SSH agent
  --ref REF      use this commit or branch of the dotfiles (default: main)
  --repo URL     use another copy of the repo, for testing
END
}

say() { printf '\n==> %s\n' "$*"; }
die() {
  printf 'bootstrap: %s\n' "$*" >&2
  exit 1
}

# fetch URL SHA256 FILE
fetch() {
  curl -fsSL --retry 3 -o "$3" "$1"
  echo "$2  $3" | sha256sum --check --quiet || die "wrong checksum for $1"
}

# install_chezmoi DIR
install_chezmoi() {
  fetch "https://github.com/twpayne/chezmoi/releases/download/v$CHEZMOI_VERSION/chezmoi_${CHEZMOI_VERSION}_linux_amd64.tar.gz" \
    "$CHEZMOI_SHA256" "$WORK/chezmoi.tar.gz"
  mkdir -p "$1"
  tar -xzf "$WORK/chezmoi.tar.gz" -C "$1" chezmoi
}

# Prints the packages of "$@" that aren't installed
missing_packages() {
  local package
  for package in "$@"; do
    [ "$(dpkg-query -W -f='${db:Status-Status}' "$package" 2> /dev/null)" = installed ] || echo "$package"
  done
}

# What this script itself needs. chezmoi installs the rest (home/run_*_before_10-*).
install_base_packages() {
  local missing=()
  case "$FAMILY" in
    debian)
      mapfile -t missing < <(missing_packages ca-certificates curl git)
      if [ ${#missing[@]} -gt 0 ]; then
        say "Installing Debian packages with sudo: ${missing[*]}"
        sudo apt-get update
        sudo apt-get install -y --no-install-recommends "${missing[@]}"
      fi
      ;;
    arch) sudo pacman -Syu --needed --noconfirm ca-certificates curl git ;;
    fedora) sudo dnf install -y ca-certificates curl git ;;
  esac
}

# Clones the dotfiles, or moves an existing clone, to $REF
get_dotfiles() {
  if [ ! -d "$SOURCE/.git" ]; then
    git clone --quiet "$REPO" "$SOURCE"
  else
    git -C "$SOURCE" fetch --quiet "$REPO" '+refs/heads/*:refs/remotes/origin/*'
  fi
  if git -C "$SOURCE" show-ref --quiet --verify "refs/remotes/origin/$REF"; then
    git -C "$SOURCE" checkout --quiet "$REF"
    git -C "$SOURCE" merge --quiet --ff-only "origin/$REF"
  else
    # A commit: stay exactly there, so `chezmoi update` can't follow main
    git -C "$SOURCE" checkout --quiet --detach "$REF"
  fi
  echo "Dotfiles at $(git -C "$SOURCE" log -1 --format='%h (%s)')"
}

# The questions in .chezmoi.toml.tmpl that the options already answer
answers() {
  ANSWERS=(--promptBool "Is this a server=$SERVER")
  if [ "$SERVER" = true ]; then
    ANSWERS+=(--promptBool "Install with-secrets for root=$SECRETS")
    if [ -n "$NAME" ]; then
      ANSWERS+=(--promptString "Name to show instead of the hostname (blank to show the hostname)=$NAME")
    fi
    # chezmoi asks only once, so change an answer that is already stored
    if [ -f "$CONFIG" ]; then
      if [ -n "$NAME" ]; then sed -i "s/^\( *server_name = \).*/\1\"$NAME\"/" "$CONFIG"; fi
      if [ "$SECRETS" = true ]; then sed -i 's/^\( *server_secrets = \).*/\1true/' "$CONFIG"; fi
    fi
  fi
}

# --secrets may have been given in an earlier run
read_secrets_answer() {
  if grep -q '^ *server_secrets = true' "$CONFIG"; then SECRETS=true; fi
}

# Saves every existing file that the next `chezmoi apply` replaces or deletes
back_up() {
  local list="$WORK/replaced" line path
  : > "$list"
  while IFS= read -r line; do
    path="${line:3}"
    if [ -d "$HOME/$path" ] && [ ! -L "$HOME/$path" ]; then
      # A folder's own entry is about its permissions, unless it gets deleted
      if [ "${line:1:1}" = D ]; then (cd "$HOME" && find "$path" ! -type d) >> "$list"; fi
    elif [ -e "$HOME/$path" ] || [ -L "$HOME/$path" ]; then
      echo "$path" >> "$list"
    fi
  done < <("$CHEZMOI" status --exclude=scripts)
  if [ -s "$list" ]; then
    BACKUP="$HOME/dotfiles-backup-$(date +%Y%m%d-%H%M%S).tar.gz"
    (umask 077 && tar -czf "$BACKUP" -C "$HOME" --verbatim-files-from -T "$list")
    echo "Saved $(wc -l < "$list") existing files to $BACKUP"
  fi
}

preview() {
  local dir="$WORK/preview"
  mkdir -p "$dir"
  install_chezmoi "$dir"
  SOURCE="$dir/dotfiles"
  # On a machine that is set up already, start from a copy of its answers and of
  # chezmoi's record of the scripts it has run
  if [ -f "$CONFIG" ]; then cp "$CONFIG" "$dir/chezmoi.toml"; fi
  if [ -f "${CONFIG%/*}/chezmoistate.boltdb" ]; then cp "${CONFIG%/*}/chezmoistate.boltdb" "$dir/state.boltdb"; fi
  CONFIG="$dir/chezmoi.toml"
  if command -v git > /dev/null; then
    get_dotfiles
  else
    mkdir "$SOURCE"
    curl -fsSL "$REPO/archive/$REF.tar.gz" | tar -xz --strip-components=1 -C "$SOURCE"
  fi
  local chezmoi=("$dir/chezmoi" --source "$SOURCE" --config "$CONFIG" --cache "$dir/cache"
    --persistent-state "$dir/state.boltdb")
  answers
  "${chezmoi[@]}" init "${ANSWERS[@]}" --promptDefaults
  read_secrets_answer

  if [ "$SERVER" = true ]; then
    local packages=(ca-certificates curl git tmux unzip zsh)
    if [ "$SECRETS" = true ]; then packages+=(python3); fi
    say "Debian packages to install (with sudo)"
    missing_packages "${packages[@]}" | sed 's/^/  /' | grep . || echo "  none"
  fi
  # status prints two columns; the second is what apply would do to the file
  say "Files to create"
  "${chezmoi[@]}" status --exclude=scripts,externals,dirs | sed -n 's/^.A /  ~\//p'
  say "Files to replace or delete (saved first)"
  # One line for each download from .chezmoiexternal.toml, which can have hundreds of files
  "${chezmoi[@]}" status --exclude=scripts,dirs | sed -n 's/^.[MD] //p' | awk '
    match($0, /^(\.oh-my-zsh|\.config\/zsh\/custom\/(plugins|themes)\/[^\/]+)\//) {
      count[substr($0, 1, RLENGTH)]++
      next
    }
    { print "  ~/" $0 }
    END { for (dir in count) print "  ~/" dir " (" count[dir] " files)" }' | grep . || echo "  none"
  say "zsh code to download, each at a fixed commit"
  sed -n 's/^ *url = "\(.*\)"/  \1/p' "$SOURCE/home/.chezmoiexternal.toml"
  say "Tools to install to ~/.local/share/mise"
  if [ "$SERVER" = true ]; then
    sed -n '/^\[tools\]/,$ s/^\(.*\) = .*/\1/p' "$SOURCE/home/dot_config/mise/conf.d/00-common.toml"
  else
    sed -n '/^\[tools\]/,$ s/^\(.*\) = .*/\1/p' "$SOURCE"/home/dot_config/mise/{conf.d/00-common,config}.toml
  fi | while read -r tool; do
    echo "  $tool $(grep -A1 -xF "[[tools.$tool]]" "$SOURCE/home/dot_config/mise/mise.lock" | sed -n 's/^version = "\(.*\)"/\1/p')"
  done
  local scripts
  scripts=$("${chezmoi[@]}" status --include=scripts | sed 's/^.../  /')
  say "Scripts to run"
  echo "${scripts:-  none}"
  if [[ "$scripts" == *install-server-secrets* ]]; then
    say "Programs to install to /usr/local/bin (with sudo)"
    printf '  bws\n  with-secrets\n'
  fi
  say "Nothing was changed."
}

# Builds rbw, unlocks the vault and lets git use its SSH keys
set_up_vault() {
  export PATH="$HOME/.cargo/bin:$PATH"
  if ! command -v rbw > /dev/null; then
    say "Building rbw $RBW_VERSION"
    "$HOME/.local/bin/mise" exec -- cargo install --locked --version "$RBW_VERSION" rbw
  fi
  say "Unlocking the Bitwarden vault"
  rbw unlock # logs in first if needed, then starts the agent that serves the SSH keys

  # The same folder that rbw picks (see env.zsh)
  local sockets="${TMPDIR:-/tmp}/rbw-$UID" greeting
  if [ -n "${XDG_RUNTIME_DIR:-}" ]; then sockets="$XDG_RUNTIME_DIR/rbw"; fi
  export SSH_AUTH_SOCK="$sockets/ssh-agent-socket"
  (umask 077 && mkdir -p "$HOME/.ssh")
  # Without github.com in known_hosts, ssh would stop to ask about its key
  ssh-keygen -F github.com > /dev/null 2>&1 || ssh-keyscan github.com >> "$HOME/.ssh/known_hosts" 2> /dev/null
  # ssh -T exits 1 even on success, so check its output instead
  greeting=$(ssh -T git@github.com 2>&1 || true)
  if [[ "$greeting" == *"successfully authenticated"* ]]; then
    git -C "$SOURCE" remote set-url origin git@github.com:bobdagecko/dotfiles.git
    echo "GitHub accepts your SSH key, so the dotfiles now use SSH."
  else
    echo "GitHub didn't accept an SSH key. The dotfiles stay on HTTPS, which can pull but not push."
  fi
}

main() {
  local system release
  SERVER=false SECRETS=false PREVIEW=false RBW=true NAME="" REF=main BACKUP=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --server) SERVER=true ;;
      --secrets) SECRETS=true ;;
      --preview) PREVIEW=true ;;
      --no-rbw) RBW=false ;;
      --name | --ref | --repo)
        [ $# -ge 2 ] || die "$1 needs a value"
        case "$1" in
          --name) NAME="$2" ;;
          --ref) REF="$2" ;;
          --repo) REPO="$2" ;;
        esac
        shift
        ;;
      -h | --help)
        usage
        exit 0
        ;;
      *)
        usage >&2
        die "unknown option: $1"
        ;;
    esac
    shift
  done

  [ "$(id -u)" -ne 0 ] || die "run this as your normal user, not as root"
  [ "$(uname -s)-$(uname -m)" = Linux-x86_64 ] || die "only 64-bit Intel/AMD Linux is supported"
  [[ "$NAME" =~ ^[A-Za-z0-9._-]*$ ]] || die "--name may only contain letters, digits, dots, dashes and underscores"
  if [ "$SERVER" = false ] && { [ "$SECRETS" = true ] || [ -n "$NAME" ]; }; then
    die "--name and --secrets are only for --server"
  fi
  # In a subshell, because this file sets NAME and other common variables
  # shellcheck source=/dev/null
  system=$(. /etc/os-release && echo "$ID ${ID_LIKE:-}")
  # shellcheck source=/dev/null
  release=$(. /etc/os-release && echo "$ID ${VERSION_ID:-}")
  case " $system " in
    *" debian "* | *" ubuntu "*) FAMILY=debian ;;
    *" arch "*) FAMILY=arch ;;
    *" fedora "*) FAMILY=fedora ;;
    *) die "unsupported system: $release" ;;
  esac
  if [ "$SERVER" = true ] && [ "$release" != "debian 13" ]; then
    die "--server is only tested on Debian 13, and this is $release"
  fi

  WORK=$(mktemp -d)
  trap 'rm -rf "$WORK"' EXIT
  SOURCE="$HOME/.local/share/chezmoi"
  CONFIG="$HOME/.config/chezmoi/chezmoi.toml"

  if [ "$PREVIEW" = true ]; then
    command -v curl > /dev/null || die "--preview needs curl"
    preview
    return
  fi

  install_base_packages

  export PATH="$HOME/.local/bin:$HOME/bin:$PATH"
  if ! command -v chezmoi > /dev/null; then
    say "Installing chezmoi $CHEZMOI_VERSION to ~/.local/bin"
    install_chezmoi "$HOME/.local/bin"
  fi
  CHEZMOI=$(command -v chezmoi)
  if [ ! -x "$HOME/.local/bin/mise" ]; then
    say "Installing mise $MISE_VERSION to ~/.local/bin"
    fetch "https://github.com/jdx/mise/releases/download/v$MISE_VERSION/mise-v$MISE_VERSION-linux-x64" \
      "$MISE_SHA256" "$WORK/mise"
    install -D -m 755 "$WORK/mise" "$HOME/.local/bin/mise"
  fi

  say "Getting the dotfiles"
  get_dotfiles
  answers
  "$CHEZMOI" init "${ANSWERS[@]}"
  read_secrets_answer

  say "Applying the dotfiles"
  back_up
  # --force: the files it would ask about were just saved
  "$CHEZMOI" apply --force --keep-going ||
    die "some steps failed, see the errors above. Running the same command again repeats only those."

  if [ "$SERVER" = false ]; then
    if [ "$RBW" = true ]; then set_up_vault; fi
    say "Done. Open a new terminal."
    return
  fi

  say "Done"
  if [ -n "$BACKUP" ]; then echo "Your old files are in $BACKUP"; fi
  if [ "$SECRETS" = true ] && [ ! -e /etc/with-secrets.json ]; then
    echo "Store this server's Secrets Manager token: sudo with-secrets --setup"
  fi
  if [ "$(getent passwd "$(id -un)" | cut -d: -f7)" != /usr/bin/zsh ]; then
    cat <<'END'
Your login shell is unchanged. Try the new one first:
  zsh -l
If it works, make it your login shell. Keep this session open until a second login worked:
  chsh -s /usr/bin/zsh
END
  else
    echo "zsh is already your login shell. Keep this session open until a second login worked."
  fi
}

main "$@"
