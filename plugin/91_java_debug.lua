-- [[ Java debugging ]]
-- nvim-dap driving java-debug inside jdtls, launching from the IntelliJ run configs our repos ship

vim.pack.add {
  'https://github.com/mfussenegger/nvim-dap',
  { src = 'https://github.com/igorlfs/nvim-dap-view', version = vim.version.range '1.*' },
}
local dap = require 'dap'
local dapview = require 'dap-view'

-- nvim-dap's default signs are letters in SignColumn gray and the stopped line uses debugPC, which
-- tokyonight makes nearly invisible. DapStoppedLine is tokyonight's amber tint meant for this; the
-- link is only a fallback for colorschemes that don't define it.
vim.api.nvim_set_hl(0, 'DapStoppedLine', { default = true, link = 'Visual' })
vim.fn.sign_define('DapStopped', { text = '→', texthl = 'DiagnosticWarn', linehl = 'DapStoppedLine', numhl = 'DiagnosticWarn' })
vim.fn.sign_define('DapBreakpoint', { text = '●', texthl = 'DiagnosticError' })
vim.fn.sign_define('DapBreakpointCondition', { text = '◆', texthl = 'DiagnosticError' })
vim.fn.sign_define('DapBreakpointRejected', { text = '○', texthl = 'Comment' })

-- One tabbed window (switch views with the letter in its winbar, g? for keymaps) plus a console window
-- for the launched process; dap-view sets terminal_win_cmd itself, so none here.
-- keep_terminal: open on session start, close the views when it ends but keep the console. A Dropwizard
-- app that dies during startup prints its stack trace there, so it must survive the session.
-- :DapViewClose! clears it (<leader>du reopens the views first, then closes everything).
dapview.setup {
  auto_toggle = 'keep_terminal',
  -- Console on the right puts the views bottom-left, under where the cursor usually is in code, so <C-w>j
  -- lands there in one move
  windows = { terminal = { position = 'right' } },
  -- Variable values as virtual text while stopped (inline, right after the variable name)
  virtual_text = { enabled = true },
}

-- Where to show the stopped line. Vim's default 'uselast' falls back to the previous window when focus is
-- in a non-file window (e.g. the console); if that's dap-view's window it fails with E1513 (winfixbuf),
-- or if it's the console it replaces the console. Prefer a window already showing the file instead.
dap.defaults.fallback.switchbuf = 'usevisible,useopen,uselast'

-- nvim-dap also reads .vscode/launch.json by default. Ours are stale IntelliJ mirrors and not even
-- valid JSON for its strict parser, so only the .run configs below are offered.
dap.providers.configs['dap.launch.json'] = nil

-- [[ IntelliJ run configurations as launch configs ]]
-- Every Java repo ships `.run/*.run.xml` Application configs, and IntelliJ is where the team maintains
-- them. Rather than mirror them in launch.json, read them on every `dap.continue()` so edits and new
-- configs show up without a reload. Across ~240 configs in the workspace java-debug only needs seven
-- fields; plugin extension blocks (AWS toolkit "current connection", EnvFile, coverage) are ignored,
-- so AWS credentials must come from the shell.
local JDK11 = '/Library/Java/JavaVirtualMachines/temurin-11.jdk/Contents/Home'

---@param s string
---@return string
local function xml_unescape(s) return (s:gsub('&quot;', '"'):gsub('&lt;', '<'):gsub('&gt;', '>'):gsub('&amp;', '&')) end

---@param path string absolute path to a .run.xml file
---@param root string repo root: IntelliJ's $PROJECT_DIR$ and its default working directory
---@return table | nil nvim-dap launch config, nil for non-Application configs (JUnit, Python, ...)
local function parse_run_xml(path, root)
  local xml = table.concat(vim.fn.readfile(path), '\n')
  if not xml:find('type="Application"', 1, true) then return nil end
  local root_repl = root:gsub('%%', '%%%%')
  local function expand(v) return (xml_unescape(v):gsub('%$PROJECT_DIR%$', root_repl)) end
  local function option(name)
    local v = xml:match('<option name="' .. name .. '" value="([^"]*)"')
    return v and expand(v) or nil
  end
  local env = {}
  for k, v in xml:gmatch '<env name="([^"]*)" value="([^"]*)"' do
    env[k] = expand(v)
  end
  -- ALTERNATIVE_JRE_PATH is an IntelliJ SDK name: "11", "temurin-11", "corretto-11", or a full path
  local jre = option 'ALTERNATIVE_JRE_PATH'
  return {
    type = 'java',
    request = 'launch',
    name = xml:match '<configuration [^>]-name="([^"]*)"',
    mainClass = option 'MAIN_CLASS_NAME',
    projectName = xml:match '<module name="([^"]*)"', -- IntelliJ module name == Maven artifactId; see on_config below
    args = option 'PROGRAM_PARAMETERS' or '',
    vmArgs = option 'VM_PARAMETERS',
    env = env,
    cwd = option 'WORKING_DIRECTORY' or root,
    javaExec = (jre and jre:find('11', 1, true)) and JDK11 .. '/bin/java' or nil,
  }
end

dap.providers.configs['intellij-run'] = function(bufnr)
  if vim.bo[bufnr].filetype ~= 'java' then return {} end
  local root = vim.fs.root(bufnr, { '.git', 'mvnw', 'gradlew' }) or vim.fn.getcwd()
  local configs = {}
  for _, path in ipairs(vim.fn.glob(root .. '/.run/*.run.xml', true, true)) do
    local config = parse_run_xml(path, root)
    if config then table.insert(configs, config) end
  end
  return configs
end

-- Before a launch: build, like the `Make` step in the IntelliJ configs (nvim-jdtls doesn't, and a workspace jdtls
-- hasn't built yet fails with ClassNotFoundException), then fix up the project name.
-- jdtls names a project after its artifactId or, in workspaces imported by newer versions, `<groupId>-<artifactId>`.
-- If it rejects the artifactId, use the longer name it wrote to the module's .project file.
dap.listeners.on_config['jdtls-prepare'] = function(config)
  local client = config.type == 'java' and config.request == 'launch' and config.projectName and vim.lsp.get_clients({ name = 'jdtls', bufnr = 0 })[1]
  if not client then return config end
  client:request_sync('java/buildWorkspace', false, 60000)

  local request = { command = 'vscode.java.resolveClasspath', arguments = { config.mainClass, config.projectName } }
  local response = client:request_sync('workspace/executeCommand', request, 10000)
  if not (response and response.err and response.err.message:find('not a valid java project', 1, true)) then return config end

  config = vim.deepcopy(config)
  for _, path in ipairs(vim.fn.glob(client.root_dir .. '/**/.project', true, true)) do
    local name = table.concat(vim.fn.readfile(path), '\n'):match '<name>([^<]+)</name>'
    if name and vim.endswith(name, '-' .. config.projectName) then
      config.projectName = name
      break
    end
  end
  return config
end

-- java-debug reports a successful disconnect but leaves the launched app running, still holding its ports. So quit
-- also stops the app: SIGTERM once the debugger has detached, which lets shutdown hooks run, then report the result.
---@type integer | nil job of the last launched app
local app_job
dap.listeners.after.event_initialized['track-app'] = function(session)
  app_job = session.term_buf and vim.api.nvim_buf_is_valid(session.term_buf) and vim.b[session.term_buf].terminal_job_id or nil
end

local function quit()
  local job = app_job
  local function running() return job ~= nil and vim.fn.jobwait({ job }, 0)[1] == -1 end

  local function stop_app()
    if not running() then return vim.notify 'Debug: nothing running' end
    local pid = vim.fn.jobpid(job)
    vim.notify('Debug: stopping (pid ' .. pid .. ')...')
    vim.uv.kill(pid, 'sigterm')
    local checks = 0
    local function check()
      checks = checks + 1
      if not running() then return vim.notify 'Debug: stopped' end
      if checks == 75 then return vim.notify('Debug: still running after 15s, pid ' .. pid, vim.log.levels.WARN) end
      vim.defer_fn(check, 200)
    end
    check()
  end

  if dap.session() then
    dap.terminate { on_done = vim.schedule_wrap(stop_app) }
  else
    stop_app()
  end
end

local map = function(keys, fn, desc) vim.keymap.set('n', keys, fn, { desc = desc }) end
map('<leader>dc', dap.continue, 'Debug: [C]ontinue, or pick a run config')
map('<leader>dl', dap.run_last, 'Debug: re-run [L]ast config')
map('<leader>dq', quit, 'Debug: [Q]uit session and stop the app')
map('<leader>db', dap.toggle_breakpoint, 'Debug: toggle [B]reakpoint')
map('<leader>dB', function() dap.set_breakpoint(vim.fn.input 'Breakpoint condition: ') end, 'Debug: conditional [B]reakpoint')
map('<leader>di', dap.step_into, 'Debug: step [I]nto')
map('<leader>do', dap.step_over, 'Debug: step [O]ver')
map('<leader>dO', dap.step_out, 'Debug: step [O]ut')
-- true: closing also hides the console window, not just the views
map('<leader>du', function() dapview.toggle(true) end, 'Debug: toggle [U]I')
-- No expression: word under cursor in normal mode, the selection in visual. enter = true focuses the
-- float so objects can be expanded; q closes it.
vim.keymap.set({ 'n', 'v' }, '<leader>de', function() dapview.hover(nil, true) end, { desc = 'Debug: [E]valuate under cursor' })
