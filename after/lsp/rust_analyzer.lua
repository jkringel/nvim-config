---@type vim.lsp.Config
return {
  settings = {
    ['rust-analyzer'] = {
      check = { command = 'clippy' }, -- clippy lints in the editor instead of plain `cargo check`
    },
  },
}
