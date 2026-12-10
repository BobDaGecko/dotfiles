#!/bin/bash
# Sets up a server or a PC from zero, from the commit that is checked out here,
# and checks the result.
#
# usage: tests/ci.sh server|pc
#
# Only for a throwaway Debian 13: it needs root, and adds a user who may use
# sudo without a password.
# shellcheck disable=SC2016 # single quotes are deliberate: the new user's shell expands them
set -euo pipefail

MACHINE="$1"
REPO="$(cd "$(dirname "$0")/.." && pwd)"
TESTER=citest
failed=0

# check NAME EXPECTED ACTUAL
check() {
  if [ "$2" = "$3" ]; then
    echo "ok   $1"
  else
    printf 'FAIL %s\n     expected: %s\n     got:      %s\n' "$1" "$2" "$3"
    failed=1
  fi
}

# Runs a script as the new user, with the PATH of the installed shell
as_user() {
  sudo -H --preserve-env=GITHUB_TOKEN -u "$TESTER" env TERM=xterm-256color \
    PATH="/home/$TESTER/.local/share/mise/shims:/home/$TESTER/.local/bin:/usr/local/bin:/usr/bin:/bin" \
    bash -c "cd; $1" < /dev/null
}

apt-get install -y --no-install-recommends shellcheck sudo systemd python3 > /dev/null
useradd -m -s /bin/bash "$TESTER"
echo "$TESTER ALL=(ALL) NOPASSWD: ALL" > "/etc/sudoers.d/$TESTER"
git config --global --add safe.directory '*' # the checkout belongs to another user
git clone --quiet --bare "$REPO" "/home/$TESTER/remote.git"
cp "$REPO/bootstrap.sh" "/home/$TESTER/"
chown -R "$TESTER:" "/home/$TESTER"
ref=$(git -C "$REPO" rev-parse HEAD)

echo "== scripts"
# The scripts in ~/.local/bin that aren't templates (those are checked once rendered, below)
mapfile -t bin_scripts < <(find "$REPO/home/dot_local/bin" -name 'executable_*' ! -name '*.tmpl')
check "shellcheck" "" "$(shellcheck "$REPO"/bootstrap.sh "$REPO"/scripts/*.sh "$REPO"/tests/*.sh "$REPO"/tests/checks/*.sh "${bin_scripts[@]}")"

if [ "$MACHINE" = server ]; then
  setup="bash ~/bootstrap.sh --server --secrets --name shown-name --repo ~/remote.git --ref $ref"
  as_user 'echo "my old zshrc" > ~/.zshrc'
else
  # The answers that a person would give
  as_user 'mkdir -p ~/.config/chezmoi && printf "[data]\nname = \"n\"\nemail = \"e@example.invalid\"\nbw_email = \"b@example.invalid\"\nbws_dev_project_id = \"\"\n" > ~/.config/chezmoi/chezmoi.toml'
  setup="bash ~/bootstrap.sh --no-rbw --repo ~/remote.git --ref $ref"
fi

echo "== first run"
as_user "$setup"
echo "== second run"
second=$(as_user "$setup")

echo "== result"
check "the second run doesn't install, download or save anything" "" "$(grep -E 'Installing|Saved|mise' <<< "$second" || true)"
check "chezmoi status is empty" "" "$(as_user 'chezmoi status 2>&1')"
check "no tool is missing" "" "$(as_user 'mise ls --missing 2>&1')"
check "mise.lock is unchanged" "" "$(as_user 'cmp ~/.config/mise/mise.lock ~/.local/share/chezmoi/home/dot_config/mise/mise.lock 2>&1')"
# script gives zsh a terminal, which GitHub's runner doesn't have
check "zsh starts without a message" "" "$(as_user 'script -qec "zsh -i -c exit > ~/zsh.out 2>&1" /dev/null; cat ~/zsh.out')"
check "Neovim starts without a message" "" "$(as_user 'nvim --headless +qa 2>&1')"
scripts=$(as_user 'for f in ~/.local/share/chezmoi/home/run_*.tmpl; do chezmoi execute-template < "$f" > ~/script.sh; [ ! -s ~/script.sh ] || shellcheck ~/script.sh; done 2>&1')
check "the rendered scripts pass shellcheck" "" "$scripts"

if [ "$MACHINE" = server ]; then
  check "the tools are the server's" "aqua:joshmedeski/sesh bat btop claude delta duf dust eza fd fzf jq lazygit neovim ripgrep zoxide" \
    "$(as_user 'mise ls 2>/dev/null' | awk '{print $1}' | xargs)"
  check "no vault, compiler or language tools" "" \
    "$(as_user 'for c in rbw cargo go node java gcc make gh direnv; do command -v $c; done; ls -d ~/.config/rbw ~/.local/bin/with-secrets ~/.config/mise/config.toml ~/.local/share/nvim/mason 2>/dev/null' || true)"
  check "the old .zshrc was saved" "my old zshrc" "$(as_user 'tar -xzOf ~/dotfiles-backup-*.tar.gz .zshrc')"
  check "the login shell is unchanged" /bin/bash "$(getent passwd "$TESTER" | cut -d: -f7)"
  check "the prompt shows the chosen name" "%n@shown-name" "$(as_user 'zsh -i -c "print -r -- \$POWERLEVEL9K_CONTEXT_REMOTE_TEMPLATE"')"
  check "root owns bws and with-secrets" "root 755 root 755" "$(stat -c '%U %a' /usr/local/bin/bws /usr/local/bin/with-secrets | xargs)"
  echo "== with-secrets on a server"
  cp /usr/local/bin/with-secrets /root/with-secrets
  "$REPO/tests/with-secrets-server.py" /root/with-secrets || failed=1
else
  echo "== with-secrets on a PC"
  as_user 'git clone --quiet ~/remote.git ~/dotfiles && bash ~/dotfiles/tests/with-secrets.sh' || failed=1
fi

# Each piece adds its own checks in tests/checks/NAME.sh. They run here with
# check, as_user, MACHINE and REPO, and on a PC with tests/local-checks.sh.
for f in "$REPO"/tests/checks/*.sh; do
  echo "== $(basename "$f" .sh)"
  # shellcheck source=/dev/null
  . "$f"
done

[ "$failed" = 0 ] && echo "All checks passed."
exit "$failed"
