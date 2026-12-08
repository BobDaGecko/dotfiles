-- Only on servers: an editor for config files. No language servers, no downloaded
-- tools and nothing that needs a compiler. Vim's own syntax files do the highlighting.
local specs = {
  -- The news popup would write to lazyvim-server.json, which chezmoi manages
  { "LazyVim/LazyVim", opts = { news = { lazyvim = false, neovim = false } } },
}
for _, plugin in ipairs({
  "mason-org/mason.nvim",
  "mason-org/mason-lspconfig.nvim",
  "neovim/nvim-lspconfig",
  "nvim-treesitter/nvim-treesitter",
  "nvim-treesitter/nvim-treesitter-textobjects",
  "windwp/nvim-ts-autotag",
  "folke/ts-comments.nvim",
  "folke/lazydev.nvim",
  "stevearc/conform.nvim",
  "mfussenegger/nvim-lint",
}) do
  specs[#specs + 1] = { plugin, enabled = false }
end
return specs
