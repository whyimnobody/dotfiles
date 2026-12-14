-- Options are automatically loaded before lazy.nvim startup
-- Default options that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua
-- Add any additional options here

vim.opt.colorcolumn = "80,88,120"

-- LazyVim's options run first and clear 'clipboard' when SSH_CONNECTION is
-- set (Mosh sets it). require() would return the cached module and leave
-- yy local, so call the applicator again.
require("config.clipboard")()

-- Set the fold method to indentation instead of expr
-- https://vimhelp.org/fold.txt.html#fold-methods
vim.opt.foldmethod = "indent"

vim.filetype.add({
  extension = {
    postcss = "postcss",
    pcss = "css",
  },
})

-- LSP Server to use for Python.
-- Set to "basedpyright" to use basedpyright instead of pyright.
-- vim.g.lazyvim_python_lsp = "basedpyright"
-- Set to "ruff_lsp" to use the old LSP implementation version.

vim.g.lazyvim_picker = "snacks"
