-- Ctrl+H/J/K/L move between Neovim splits and tmux panes as one: at the last
-- split, the key moves on to the next tmux pane. tmux.conf has the other half.
local function move(direction)
  return function()
    require("smart-splits")["move_cursor_" .. direction]()
  end
end

return {
  "smart-splits-nvim/smart-splits.nvim",
  version = "^3.0.0",
  -- Not lazy: tmux learns this pane runs Neovim only once the plugin loads,
  -- and until then it would keep Ctrl+H/J/K/L for itself
  lazy = false,
  dependencies = {
    -- tmux support is its own plugin since v3. No releases yet; lazy-lock.json pins it.
    { "smart-splits-nvim/backend-tmux", main = "smart-splits-backend-tmux" },
  },
  opts = {
    mux = {
      backend = "smart-splits-backend-tmux",
      -- Neovim outside tmux is normal, not a reason to warn
      warn_if_unusable = false,
    },
  },
  -- Set through lazy.nvim, so LazyVim skips its own Ctrl+H/J/K/L window keys
  keys = {
    { "<C-h>", move("left"), desc = "Go to the left split or tmux pane" },
    { "<C-j>", move("down"), desc = "Go to the split or tmux pane below" },
    { "<C-k>", move("up"), desc = "Go to the split or tmux pane above" },
    { "<C-l>", move("right"), desc = "Go to the right split or tmux pane" },
  },
}
