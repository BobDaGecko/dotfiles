-- Keymaps are automatically loaded on the VeryLazy event
-- Default keymaps that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- Add any additional keymaps here

-- Anti-frustration
vim.keymap.set("n", "Q", "<nop>", { desc = "Nothing (no Ex mode by accident)" })

-- Fix C-c not triggering InsertLeave (important for macros/vertical edit)
vim.keymap.set("i", "<C-c>", "<Esc>", { desc = "Leave insert mode, like Esc" })

-- Join line but keep cursor in place (plain J jumps you)
vim.keymap.set("n", "J", "mzJ`z", { desc = "Join lines, cursor stays put" })

-- Move visual selection up/down (LazyVim uses <A-j>/<A-k> but these feel better in visual)
vim.keymap.set("v", "J", ":m '>+1<CR>gv=gv", { desc = "Move selection down" })
vim.keymap.set("v", "K", ":m '<-2<CR>gv=gv", { desc = "Move selection up" })

-- Paste over selection without trashing your register
vim.keymap.set("x", "<leader>P", [["_dP]], { desc = "Paste over selection, keep register" })

-- Location list nav (LazyVim doesn't bind  <leader>j/<leader>k)
vim.keymap.set("n", "<leader>k", "<cmd>lnext<CR>zz", { desc = "Next location list item (centered)" })
vim.keymap.set("n", "<leader>j", "<cmd>lprev<CR>zz", { desc = "Prev location list item (centered)" })

-- Centered search navigation
vim.keymap.set("n", "n", "nzzzv", { desc = "Next search result (centered)" })
vim.keymap.set("n", "N", "Nzzzv", { desc = "Prev search result (centered)" })

-- Centered half-page scrolling
vim.keymap.set("n", "<C-d>", "<C-d>zz", { desc = "Scroll down half page (centered)" })
vim.keymap.set("n", "<C-u>", "<C-u>zz", { desc = "Scroll up half page (centered)" })
