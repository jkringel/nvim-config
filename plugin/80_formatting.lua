-- [[ Formatting ]]

vim.pack.add { 'https://github.com/stevearc/conform.nvim' }
require('conform').setup {
  format_on_save = function(bufnr)
    local disable_filetypes = { java = true }
    if disable_filetypes[vim.bo[bufnr].filetype] then return nil end
    return { timeout_ms = 500 }
  end,
  default_format_opts = {
    lsp_format = 'fallback',
  },
  formatters_by_ft = {
    -- Prettier only in repos that use it (see require_cwd below). No LSP fallback, so repos without
    -- Prettier aren't reformatted by the TypeScript server's own style.
    javascript = { 'prettierd', lsp_format = 'never' },
    javascriptreact = { 'prettierd', lsp_format = 'never' },
    typescript = { 'prettierd', lsp_format = 'never' },
    typescriptreact = { 'prettierd', lsp_format = 'never' },
    -- JSON too. Without Prettier, jsonls still formats it (the LSP fallback).
    json = { 'prettierd' },
    jsonc = { 'prettierd' },
  },
  formatters = {
    -- Skip projects with no Prettier config file or "prettier" key in package.json
    prettierd = { require_cwd = true },
  },
}

vim.keymap.set({ 'n', 'v' }, '<leader>f', function() require('conform').format { async = true } end, { desc = '[F]ormat buffer' })
