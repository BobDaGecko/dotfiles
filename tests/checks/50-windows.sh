# shellcheck shell=bash
# Sourced by tests/ci.sh and tests/local-checks.sh.
# The WSL pieces: nvim-win (PC only) and Neovim's vim.ui.open on WSL. Both are
# tried with stand-ins for wslpath, explorer.exe and nvim that log what they
# were given to $W50/log, so this runs anywhere, WSL or not.
# shellcheck disable=SC2016 # the quoted scripts expand in the test home

# In CI the shims are already on the PATH; locally the sandbox may point
# MISE_DATA_DIR at a test install, so put its shims first.
shims='PATH="${MISE_DATA_DIR:-$HOME/.local/share/mise}/shims:$PATH"'

# Start of a test-home script: a scratch folder, and a function that prints
# the log on one line with the folder shown as T and the home as HOME
setup='export W50=$(mktemp -d ~/.w50.XXXXXX)
  showlog() {
    local log bs; log=$(paste -sd ";" - < "$W50/log"); bs=$(printf %s "$HOME" | tr / "\\\\")
    log=${log//"$W50"/T}; log=${log//"$HOME"/HOME}; printf "%s\n" "${log//"$bs"/HOME}"
  }'

# Nothing here can run shells.ps1 (no PowerShell), but a theme that isn't valid
# JSON would only show as a plain prompt on Windows
check "the Oh My Posh theme is valid JSON" "3" \
  "$(as_user "$shims; src=~/.local/share/chezmoi; [ -d \"\$src/windows\" ] || src='$REPO'
    jq .version \"\$src/windows/p10k-rainbow.omp.json\"" 2>&1 || true)"

if [ "$MACHINE" = pc ]; then
  check "nvim-win is installed and executable" "yes" \
    "$(as_user '[ -x ~/.local/bin/nvim-win ] && echo yes || echo no')"

  # nvim-win puts $MISE_DATA_DIR/shims first on its PATH, so the stand-ins go
  # there. The nvim one logs "folder|arguments".
  nvim_win() {
    as_user "$setup"'
      mkdir -p "$W50/shims" "$W50/a b" "$W50/dir"
      cat > "$W50/shims/wslpath" << "EOF"
#!/bin/sh
printf "wslpath %s\n" "$*" >> "$W50/log"
case $2 in *c.txt) echo "$W50/a b/c.txt" ;; *) echo "$W50/dir" ;; esac
EOF
      cat > "$W50/shims/nvim" << "EOF"
#!/bin/sh
printf "nvim %s|%s\n" "$PWD" "$*" >> "$W50/log"
EOF
      chmod +x "$W50/shims/wslpath" "$W50/shims/nvim"
      cd /
      MISE_DATA_DIR=$W50 ~/.local/bin/nvim-win '"$1"' > /dev/null 2>&1 || echo "exit $?"
      showlog; rm -rf "$W50"' || true
  }
  check "nvim-win opens a Windows file path in Neovim" \
    'wslpath -u C:\a b\c.txt;nvim T/a b|-- T/a b/c.txt' "$(nvim_win "'C:\\a b\\c.txt'")"
  check "nvim-win passes ; and % in a path through" \
    'wslpath -u C:\x;y %PATH%\c.txt;nvim T/a b|-- T/a b/c.txt' "$(nvim_win "'C:\\x;y %PATH%\\c.txt'")"
  check "nvim-win opens a folder as ." 'wslpath -u C:\dir;nvim T/dir|.' "$(nvim_win "'C:\\dir'")"
  check "nvim-win fixes a drive root mangled by Windows quoting" \
    'wslpath -u C:\;nvim T/dir|.' "$(nvim_win "'C:\"'")"
  check "nvim-win with no path opens Neovim in ~" 'nvim HOME|' "$(nvim_win '')"
else
  check "servers don't get nvim-win" "no" "$(as_user '[ -e ~/.local/bin/nvim-win ] && echo yes || echo no')"
fi

# options.lua loads wsl.lua on WSL and nowhere else. (The whole config is
# checked by "Neovim starts without a message" in tests/ci.sh.)
check "options.lua loads, and wsl.lua only on WSL" "same" \
  "$(as_user "$shims"'; nvim --headless -u NONE -i NONE --cmd "set rtp^=$HOME/.config/nvim" \
    -c "lua require(\"config.options\"); io.write((package.loaded[\"config.wsl\"] ~= nil) == (vim.fn.has(\"wsl\") == 1) and \"same\" or \"differs\")" \
    -c "qa!" 2>&1' || true)"

# vim.ui.open with wsl.lua loaded: local paths go through wslpath -w, links
# don't, and explorer.exe's exit code 1 counts as success
ui_open=$(as_user "$shims; $setup"'
  mkdir -p "$W50/bin"
  cat > "$W50/bin/wslpath" << "EOF"
#!/bin/sh
printf "wslpath %s\n" "$*" >> "$W50/log"
case $2 in */bad) echo nope >&2; exit 1 ;; esac
printf "W:%s\n" "$2" | tr / "\\\\"
EOF
  cat > "$W50/bin/explorer.exe" << "EOF"
#!/bin/sh
printf "explorer %s\n" "$*" >> "$W50/log"
exit 1
EOF
  chmod +x "$W50/bin/wslpath" "$W50/bin/explorer.exe"
  cat > "$W50/test.lua" << "EOF"
vim.opt.rtp:prepend(vim.env.HOME .. "/.config/nvim")
require("config.wsl")
local function try(path)
  local cmd, err = vim.ui.open(path)
  local res = cmd and cmd:wait(5000)
  io.write(("%s:%s:%s;"):format(path, res and res.code or "-", err and err:match("^vim.ui.open: wslpath") or "-"))
end
try("~/x y.txt")
try("https://example.com/?a=1&b=2")
try("/bad")
EOF
  PATH="$W50/bin:$PATH" nvim --headless -u NONE -i NONE -c "luafile $W50/test.lua" -c "qa!" 2>&1
  echo; showlog; rm -rf "$W50"' || true)
# shellcheck disable=SC2088 # the ~ is Lua's input, shown as given
check "wsl.lua: vim.ui.open results" \
  '~/x y.txt:0:-;https://example.com/?a=1&b=2:0:-;/bad:-:vim.ui.open: wslpath;' "$(head -n 1 <<< "$ui_open")"
check "wsl.lua: what wslpath and explorer.exe were given" \
  'wslpath -w HOME/x y.txt;explorer W:HOME\x y.txt;explorer https://example.com/?a=1&b=2;wslpath -w /bad' "$(tail -n 1 <<< "$ui_open")"
