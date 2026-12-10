# shellcheck shell=bash
# Sourced by tests/ci.sh and tests/local-checks.sh.
# Every alias, function, key binding and tool has a note where it's defined,
# because `dots` reads those notes instead of a list kept somewhere else.
# Reads the repo ($REPO), so it runs the same for pc and server. Each check
# prints the lines that break the rule.

notes_zsh=("$REPO"/home/dot_config/zsh/custom/*.zsh)
notes_tmux=$REPO/home/dot_config/tmux/tmux.conf.tmpl
notes_keymaps=$REPO/home/dot_config/nvim/lua/config/keymaps.lua
notes_mise=("$REPO"/home/dot_config/mise/conf.d/*.toml "$REPO"/home/dot_config/mise/config.toml)

# file:line of each alias, function or bindkey line without a " # note"
notes_zsh_missing() {
  local f n line code
  local re_def='^[[:space:]]*(alias[[:space:]]|bindkey[[:space:]]|function[[:space:]]|[A-Za-z_][A-Za-z0-9_.:-]*[[:space:]]*\(\)[[:space:]]*\{)'
  for f in "${notes_zsh[@]}"; do
    n=0
    while IFS= read -r line || [ -n "$line" ]; do
      n=$((n + 1))
      [[ $line =~ $re_def ]] || continue
      code=${line% # *}
      if [ "$code" = "$line" ] || ! [[ ${line##* # } =~ [^[:space:]] ]]; then
        printf '%s:%s ' "${f#"$REPO"/}" "$n"
      fi
    done < "$f"
  done
}
check "zsh: every alias, function and bindkey has a note" "" "$(notes_zsh_missing)"

# Keys bound more than once (per keymap), with where. '\e' and '^[' are one key.
notes_zsh_twice() {
  local f n line key map
  local -A seen=()
  local re="^[[:space:]]*bindkey([[:space:]]+-M[[:space:]]+([^[:space:]]+))?([[:space:]]+-[a-zA-Z]+)*[[:space:]]+('([^']*)'|\"([^\"]*)\"|([^[:space:]]+))[[:space:]]+[^[:space:]#]"
  for f in "${notes_zsh[@]}"; do
    n=0
    while IFS= read -r line || [ -n "$line" ]; do
      n=$((n + 1))
      [[ $line =~ $re ]] || continue
      map=${BASH_REMATCH[2]:-main}
      key=${BASH_REMATCH[5]}${BASH_REMATCH[6]}${BASH_REMATCH[7]}
      key=${key//\\e/^[}
      key="$map ${key//\\E/^[}"
      if [ -n "${seen[$key]:-}" ]; then
        printf '%s at %s and %s:%s; ' "${key#* }" "${seen[$key]}" "${f#"$REPO"/}" "$n"
      else
        seen[$key]="${f#"$REPO"/}:$n"
      fi
    done < "$f"
  done
}
check "zsh: no key is bound twice" "" "$(notes_zsh_twice)"

# Line numbers of bind lines without -N
check "tmux: every bind has a -N note" "" \
  "$(grep -nE '^[[:space:]]*bind(-key)?[[:space:]]' "$notes_tmux" | grep -vE '[[:space:]]-N[[:space:]]' | cut -d: -f1 | paste -sd ' ' - || true)"

# Neovim: with nvim, a stand-in for vim.keymap.set records each call without a
# desc while keymaps.lua runs (so a mapping split over lines counts too).
# Without nvim (CI runs the checks as root, which has none), each line that
# calls vim.keymap.set must contain desc.
if command -v nvim > /dev/null 2>&1; then
  notes_lua=$(mktemp)
  cat > "$notes_lua" << 'EOF'
local file, found, missing = arg[1], 0, {}
vim.keymap.set = function(_, lhs, _, opts)
  found = found + 1
  if not (type(opts) == "table" and type(opts.desc) == "string" and opts.desc ~= "") then
    missing[#missing + 1] = ("%d:%s"):format(debug.getinfo(2, "l").currentline, lhs)
  end
end
dofile(file)
io.write(found == 0 and "no mappings found" or table.concat(missing, " "))
EOF
  check "Neovim: every mapping in keymaps.lua has a desc (checked by nvim)" "" \
    "$(timeout -k 2 20 nvim --headless -u NONE -i NONE -l "$notes_lua" "$notes_keymaps" < /dev/null 2>&1 || true)"
  rm -f "$notes_lua"
else
  check "Neovim: every mapping in keymaps.lua has a desc (static check, no nvim)" "" \
    "$(grep -n 'vim\.keymap\.set(' "$notes_keymaps" | grep -v 'desc[[:space:]]*=' | cut -d: -f1 | paste -sd ' ' - || true)"
fi

# file:line of each tool under [tools] without a " # note"
notes_mise_missing() {
  local f n line on
  for f in "${notes_mise[@]}"; do
    n=0 on=0
    while IFS= read -r line || [ -n "$line" ]; do
      n=$((n + 1))
      if [[ $line =~ ^[[:space:]]*\[ ]]; then
        if [[ $line =~ ^[[:space:]]*\[tools\] ]]; then on=1; else on=0; fi
        continue
      fi
      if [ "$on" = 0 ] || ! [[ $line =~ ^[[:space:]]*[^[:space:]#] ]]; then continue; fi
      if [[ $line != *' # '* ]] || ! [[ ${line##* # } =~ [^[:space:]] ]]; then
        printf '%s:%s ' "${f#"$REPO"/}" "$n"
      fi
    done < "$f"
  done
}
check "mise: every tool has a note" "" "$(notes_mise_missing)"
