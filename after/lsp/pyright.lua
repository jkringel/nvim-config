---@type vim.lsp.Config
return {
  -- pyright doesn't detect project virtualenvs on its own; point it at
  -- <root>/.venv (uv/poetry convention) so third-party imports resolve
  before_init = function(_, config)
    local venv_python = config.root_dir and (config.root_dir .. '/.venv/bin/python')
    if venv_python and vim.uv.fs_stat(venv_python) then
      config.settings = config.settings or {}
      config.settings.python = config.settings.python or {}
      config.settings.python.pythonPath = venv_python
    end
  end,
}
