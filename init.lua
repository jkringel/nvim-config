-- Startup order:
--   1. This file: only what must exist before everything else.
--   2. plugin/*.lua, which Neovim sources in name order (hence the number prefixes). Each file
--      adds its own plugins with vim.pack.add; versions are pinned in nvim-pack-lock.json.
--   3. after/lsp/<name>.lua, merged over nvim-lspconfig's config whenever that server starts.
--      vim.lsp.config() calls in plugin/ take precedence over these files.
--   4. after/ftplugin/<filetype>.lua, run for each buffer of that filetype.
--
-- Orderings that matter between plugin/ files; the rest are independent:
--   20_plugin_builds before any vim.pack.add, so build steps also run on a first install.
--   60_lsp before 61_lsp_javascript, which reads nvim-lspconfig's defaults when it's sourced.
--   30_ui (colorscheme) before 91_java_debug: a later :colorscheme would clear its fallback
--   DapStoppedLine link (tokyonight defines the group itself, so this only matters for other themes).

vim.loader.enable()

-- Must be set before any mapping that uses <leader>
vim.g.mapleader = ' '
vim.g.maplocalleader = ' '
