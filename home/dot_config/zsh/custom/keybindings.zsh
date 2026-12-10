# ── History ───────────────────────────────────────────────────────────────────
# Must run after the plugin is loaded, which OMZ handles by sourcing this file last.
bindkey '^[[A' history-substring-search-up    # Up: earlier command starting with what's typed
bindkey '^[[B' history-substring-search-down  # Down: later command starting with what's typed

# ── Line editing ──────────────────────────────────────────────────────────────
bindkey '^ ' autosuggest-accept               # Ctrl+Space: accept the grey suggestion
bindkey '^[a' _fzf_alias_widget               # Alt+A: fuzzy-find an alias
# The thefuck plugin loads after sudo and takes Esc Esc too; `fuck` still works
bindkey '\e\e' sudo-command-line              # Esc Esc: put sudo in front of the line
# Windows Terminal sends this for Shift+Enter (for Claude in tmux); else it prints junk
bindkey '^[[13;2u' accept-line                # Shift+Enter: same as Enter
