-- Tailwind class completion and hover. Where it attaches is in plugin/61_lsp_javascript.lua.
---@type vim.lsp.Config
return {
  settings = {
    tailwindCSS = {
      experimental = {
        -- Also classes inside cva(...) and cx(...) calls
        classRegex = {
          { [[cva\(([^)]*)\)]], [=[["'`]([^"'`]*).*?["'`]]=] },
          { [[cx\(([^)]*)\)]], [[(?:'|"|`)([^']*)(?:'|"|`)]] },
        },
      },
    },
  },
}
