-- [[ Plugin build steps ]]
-- Run after vim.pack installs or updates a plugin. See `:help vim.pack-events`
-- Registered before any vim.pack.add so it also covers the first install on a new machine.

vim.api.nvim_create_autocmd('PackChanged', {
  callback = function(ev)
    local name, kind = ev.data.spec.name, ev.data.kind
    if kind ~= 'install' and kind ~= 'update' then return end

    if name == 'nvim-treesitter' then
      if not ev.data.active then vim.cmd.packadd 'nvim-treesitter' end
      vim.cmd 'TSUpdate'
    end
  end,
})
