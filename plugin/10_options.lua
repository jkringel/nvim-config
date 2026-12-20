-- [[ Options, keymaps, autocmds ]]

vim.o.number = true
vim.o.relativenumber = true
vim.o.mouse = 'a'
-- The statusline shows the mode
vim.o.showmode = false
-- Scheduled because setting it can slow startup
vim.schedule(function() vim.o.clipboard = 'unnamedplus' end)
vim.o.breakindent = true
vim.o.undofile = true
vim.o.ignorecase = true
vim.o.smartcase = true
vim.o.signcolumn = 'yes'
vim.o.updatetime = 250
vim.o.timeoutlen = 300
vim.o.splitright = true
vim.o.splitbelow = true
vim.o.list = true
vim.opt.listchars = { tab = '» ', trail = '·', nbsp = '␣' }
vim.o.inccommand = 'split'
vim.o.cursorline = true
vim.o.scrolloff = 10
vim.o.confirm = true

vim.keymap.set('n', '<Esc>', '<cmd>nohlsearch<CR>')
vim.keymap.set('t', '<Esc><Esc>', '<C-\\><C-n>', { desc = 'Exit terminal mode' })

vim.diagnostic.config {
  severity_sort = true,
  float = { border = 'rounded', source = 'if_many' },
  underline = { severity = { min = vim.diagnostic.severity.WARN } },
  virtual_text = true,
  -- Open the float when jumping with [d and ]d
  jump = {
    on_jump = function(_, bufnr)
      vim.diagnostic.open_float {
        bufnr = bufnr,
        scope = 'cursor',
        focus = false,
      }
    end,
  },
}
vim.keymap.set('n', '<leader>q', vim.diagnostic.setloclist, { desc = 'Open diagnostic [Q]uickfix list' })

vim.api.nvim_create_autocmd({ 'TextYankPost', 'TextPutPost' }, {
  desc = 'Highlight yanked and pasted text',
  group = vim.api.nvim_create_augroup('highlight-yank', { clear = true }),
  callback = function() vim.hl.hl_op() end,
})

-- Keep synthetic buffers (terminals, jdtls decompiled sources) out of the
-- buffer list so pickers and :bnext cycling only see real files
local unlist_group = vim.api.nvim_create_augroup('unlist-synthetic-buffers', { clear = true })
vim.api.nvim_create_autocmd('TermOpen', {
  desc = 'Unlist terminal buffers',
  group = unlist_group,
  callback = function() vim.bo.buflisted = false end,
})
vim.api.nvim_create_autocmd('BufEnter', {
  desc = 'Unlist jdtls decompiled source buffers',
  group = unlist_group,
  pattern = 'jdt://*',
  callback = function() vim.bo.buflisted = false end,
})
