-- [[ JS/TS project detection ]]
-- Where the TypeScript, ESLint, and Tailwind servers attach, wrapping nvim-lspconfig's root detection.
-- These stay out of after/lsp/ because they call nvim-lspconfig's own root_dir, which a config file
-- can't read while that same config is being resolved.

-- First of `names` found at or above `path`, as a full path. Paths inside node_modules search from the
-- directory that holds node_modules, so a dependency's files resolve to the project that installed it.
local function find_up(path, names)
  local dir = path:match '^(.-)/node_modules/' or vim.fs.dirname(path)
  while dir do
    for _, name in ipairs(names) do
      if vim.uv.fs_stat(dir .. '/' .. name) then return dir .. '/' .. name end
    end
    local parent = vim.fs.dirname(dir)
    dir = parent ~= dir and parent or nil
  end
end

-- Install directory and major version of the npm package `name` that a file resolves to
local function installed_package(path, name)
  local manifest = find_up(path, { 'node_modules/' .. name .. '/package.json' })
  if not manifest then return end
  local ok, json = pcall(vim.json.decode, table.concat(vim.fn.readfile(manifest), '\n'))
  return manifest:sub(1, -#('/node_modules/' .. name .. '/package.json') - 1), ok and tonumber((json.version or ''):match '^(%d+)') or nil
end

-- [[ TypeScript server selection ]]
-- `tsc` (TypeScript 7's built-in server) rejects projects on older TypeScript, e.g. any tsconfig
-- that still sets `baseUrl`. Pick per project from the nearest node_modules/typescript:
--   TypeScript >= 7, or no local TypeScript at all  -> tsc, with nvim-lspconfig's root detection
--   TypeScript  < 7                                 -> ts_ls, rooted where that TypeScript is installed
-- typescript-language-server only looks for TypeScript at its root and otherwise falls back to the copy
-- it bundles. Rooting it at the install keeps the editor on the version the project builds with; in
-- monorepos that install TypeScript per package that means one server per package.
local ts_server_wanted = {
  tsc = function(major) return major == nil or major >= 7 end,
  ts_ls = function(major) return major ~= nil and major < 7 end,
}
for name, wanted in pairs(ts_server_wanted) do
  local default_root_dir = vim.lsp.config[name].root_dir
  vim.lsp.config(name, {
    root_dir = function(bufnr, on_dir)
      local path = vim.api.nvim_buf_get_name(bufnr)
      if path:find '/node_modules/' then
        -- A dependency's file, usually reached by go-to-definition: join the server of the buffer it was opened from
        for _, b in ipairs { vim.fn.bufnr '%', vim.fn.bufnr '#' } do
          local client = b > 0 and b ~= bufnr and vim.lsp.get_clients({ name = name, bufnr = b })[1]
          if client then return on_dir(client.root_dir) end
        end
        return
      end
      local ts_dir, major = installed_package(path, 'typescript')
      if not wanted(major) then return end
      if name == 'ts_ls' then return on_dir(ts_dir) end
      if type(default_root_dir) == 'function' then return default_root_dir(bufnr, on_dir) end
      local root = vim.fs.root(bufnr, { 'package.json', '.git' })
      if root then on_dir(root) end
    end,
  })
end

-- [[ ESLint in monorepos ]]
-- The server loads ESLint from its root, so a package with its own ESLint install (e.g. on a different
-- major than the rest of the repo) gets its own server. ESLint < 9 only finds .eslintrc* files; some repos
-- keep eslintrc-style config in eslint.config.js and lint with `ESLINT_USE_FLAT_CONFIG=false eslint --config
-- eslint.config.js`, so each file's nearest config of that kind is passed to the server explicitly.
local default_eslint_root = vim.lsp.config.eslint.root_dir
vim.lsp.config('eslint', {
  root_dir = function(bufnr, on_dir)
    default_eslint_root(bufnr, function(project_root)
      local eslint_dir = installed_package(vim.api.nvim_buf_get_name(bufnr), 'eslint')
      on_dir(eslint_dir and vim.fs.relpath(project_root, eslint_dir) and eslint_dir or project_root)
    end)
  end,
  handlers = {
    -- The server asks for settings per file (scopeUri)
    ['workspace/configuration'] = function(err, params, ctx)
      local result = vim.lsp.handlers['workspace/configuration'](err, params, ctx)
      for i, item in ipairs(params.items or {}) do
        if item.scopeUri and type(result[i]) == 'table' then
          local file = vim.uri_to_fname(item.scopeUri)
          local config = find_up(file, { 'eslint.config.js', 'eslint.config.cjs' })
          local _, major = installed_package(file, 'eslint')
          if config and major and major < 9 and table.concat(vim.fn.readfile(config), '\n'):find 'module%.exports%s*=%s*{' then
            local settings = vim.deepcopy(result[i])
            settings.useFlatConfig = false
            settings.options = vim.tbl_extend('force', settings.options or {}, { overrideConfigFile = config })
            result[i] = settings
          end
        end
      end
      return result
    end,
  },
})

-- [[ Tailwind only where installed ]]
-- nvim-lspconfig falls back to any git root (Tailwind v4 needs no config file), which would start the
-- server for every HTML, CSS, JS/TS, or Markdown file in any repo.
local default_tailwind_root = vim.lsp.config.tailwindcss.root_dir
vim.lsp.config('tailwindcss', {
  root_dir = function(bufnr, on_dir)
    local path = vim.api.nvim_buf_get_name(bufnr)
    if path:find '/node_modules/' or not installed_package(path, 'tailwindcss') then return end
    default_tailwind_root(bufnr, on_dir)
  end,
})
