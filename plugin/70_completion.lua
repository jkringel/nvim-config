-- [[ Completion ]]

vim.pack.add { { src = 'https://github.com/saghen/blink.cmp', version = vim.version.range '1.*' } }
require('blink.cmp').setup {
  -- LSP snippets expand through the built-in vim.snippet
  sources = { default = { 'lsp', 'path' } },
  signature = { enabled = true },
  cmdline = {
    completion = {
      -- Menu as you type in `:` commands and input() prompts (e.g. dap-view's watch expressions), not `/` search
      menu = { auto_show = function() return vim.fn.getcmdtype() == ':' or vim.fn.getcmdtype() == '@' end },
      -- Nothing selected until <Tab>/<C-n>, so <CR> runs what you typed
      list = { selection = { preselect = false } },
    },
  },
}
