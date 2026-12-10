-- Options are automatically loaded before lazy.nvim startup
-- Default options that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua
-- Add any additional options here
--
-- Clipboard: LazyVim already sets clipboard=unnamedplus (outside SSH), and on WSL
-- it goes through xclip via WSLg, so it isn't set again here.

-- WSL: gx and :Open hand files and links to Windows (see wsl.lua)
if vim.fn.has("wsl") == 1 then
  require("config.wsl")
end
