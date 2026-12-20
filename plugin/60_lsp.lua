-- [[ LSP ]]
-- Which servers run, plus keymaps for every attached server. Per-server settings are in
-- after/lsp/<name>.lua, project detection for JS/TS servers in plugin/61_lsp_javascript.lua,
-- Java's jdtls in plugin/62_lsp_java.lua, and the picker-based LSP maps (grr, grd, ...) in
-- plugin/40_telescope.lua.

vim.pack.add { 'https://github.com/j-hui/fidget.nvim' }
require('fidget').setup {}

vim.api.nvim_create_autocmd('LspAttach', {
  group = vim.api.nvim_create_augroup('lsp-attach', { clear = true }),
  callback = function(event)
    local map = function(keys, func, desc, mode)
      mode = mode or 'n'
      vim.keymap.set(mode, keys, func, { buffer = event.buf, desc = 'LSP: ' .. desc })
    end

    map('grn', vim.lsp.buf.rename, '[R]e[n]ame')
    map('gra', vim.lsp.buf.code_action, '[G]oto Code [A]ction', { 'n', 'x' })
    map('grD', vim.lsp.buf.declaration, '[G]oto [D]eclaration')

    -- Highlight references of the word under the cursor while it rests there
    local client = vim.lsp.get_client_by_id(event.data.client_id)
    if client and client:supports_method('textDocument/documentHighlight', event.buf) then
      local highlight_augroup = vim.api.nvim_create_augroup('lsp-highlight', { clear = false })
      vim.api.nvim_create_autocmd({ 'CursorHold', 'CursorHoldI' }, {
        buffer = event.buf,
        group = highlight_augroup,
        callback = vim.lsp.buf.document_highlight,
      })

      vim.api.nvim_create_autocmd({ 'CursorMoved', 'CursorMovedI' }, {
        buffer = event.buf,
        group = highlight_augroup,
        callback = vim.lsp.buf.clear_references,
      })

      vim.api.nvim_create_autocmd('LspDetach', {
        group = vim.api.nvim_create_augroup('lsp-detach', { clear = true }),
        callback = function(event2)
          vim.lsp.buf.clear_references()
          vim.api.nvim_clear_autocmds { group = 'lsp-highlight', buffer = event2.buf }
        end,
      })
    end

    if client and client:supports_method('textDocument/inlayHint', event.buf) then
      map('<leader>Th', function() vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled { bufnr = event.buf }) end, '[T]oggle Inlay [H]ints')
    end
  end,
})

vim.pack.add { 'https://github.com/neovim/nvim-lspconfig' }

-- Servers and formatters are found on PATH. On a new machine:
--   brew install jdtls lua-language-server stylua pyright typescript typescript-language-server vscode-langservers-extracted prettierd tailwindcss-language-server
-- rust-analyzer comes from rustup, sourcekit-lsp from Xcode, and java-debug from Open VSX (see plugin/62_lsp_java.lua).
vim.lsp.enable {
  'pyright',
  'rust_analyzer',
  -- TypeScript: both servers are enabled; which one attaches is decided per project in plugin/61_lsp_javascript.lua
  'tsc', -- TypeScript 7's built-in language server (Homebrew: typescript)
  'ts_ls', -- typescript-language-server, for projects pinned to TypeScript < 7
  'eslint', -- only attaches in projects with an ESLint config
  'jsonls',
  'tailwindcss', -- only attaches in projects that install Tailwind
  'sourcekit', -- Swift via Xcode's sourcekit-lsp; roots at buildServer.json so xcode-build-server supplies flags
  'stylua',
  'lua_ls',
}
