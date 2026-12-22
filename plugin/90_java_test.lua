-- [[ Java testing ]]
-- Keybindings that run surefire in a terminal split - the same command CI runs

local mvn = vim.fn.executable 'mvnd' == 1 and 'mvnd' or 'mvn'

---@type { cmd: string[], cwd: string } | nil
local last_run

---@type integer | nil window reused across runs so repeated tests don't stack splits
local test_win

---@type fun() re-run the previous maven command; forward-declared so the terminal buffer can map it
local rerun_last

---@param cmd string[]
---@param cwd string
local function run_in_split(cmd, cwd)
  last_run = { cmd = cmd, cwd = cwd }
  local origin_win = vim.api.nvim_get_current_win()
  local prev_buf
  if test_win and vim.api.nvim_win_is_valid(test_win) then
    prev_buf = vim.api.nvim_win_get_buf(test_win)
    vim.api.nvim_set_current_win(test_win)
    vim.cmd.enew()
  else
    vim.cmd 'botright 20new'
    test_win = vim.api.nvim_get_current_win()
  end
  vim.fn.jobstart(cmd, { term = true, cwd = cwd })
  -- The other test maps are java-buffer-local, so give the split its own rerun map
  vim.keymap.set('n', '<leader>tl', rerun_last, { buffer = true, desc = 'mvn test re-run [L]ast' })
  vim.cmd 'normal! G' -- park the terminal cursor on the last line so the window follows output
  -- Drop the previous run's buffer (force also stops its job if still running)
  if prev_buf and vim.api.nvim_buf_is_valid(prev_buf) then vim.api.nvim_buf_delete(prev_buf, { force = true }) end
  -- Keep editing where you were - unless the run was triggered from the test split itself
  if origin_win ~= test_win and vim.api.nvim_win_is_valid(origin_win) then vim.api.nvim_set_current_win(origin_win) end
end

rerun_last = function()
  if not last_run then
    vim.notify('No previous test run', vim.log.levels.WARN)
    return
  end
  run_in_split(last_run.cmd, last_run.cwd)
end

-- Name of the innermost method containing the cursor, via treesitter
---@return string | nil
local function enclosing_method()
  local ok, parser = pcall(vim.treesitter.get_parser, 0)
  if not ok or not parser then return nil end
  parser:parse() -- ensure the tree exists; drawing normally triggers this, but not always (e.g. right after opening)
  local node = vim.treesitter.get_node()
  while node do
    if node:type() == 'method_declaration' then
      local name_node = node:field('name')[1]
      return name_node and vim.treesitter.get_node_text(name_node, 0) or nil
    end
    node = node:parent()
  end
end

-- Topmost directory with a pom.xml between `module_dir` and the repo root
---@param module_dir string
---@return string
local function reactor_root(module_dir)
  local root = module_dir
  local repo = vim.fs.root(module_dir, '.git')
  if not repo or repo == module_dir then return root end
  for dir in vim.fs.parents(module_dir) do
    if vim.uv.fs_stat(dir .. '/pom.xml') then root = dir end
    if dir == repo then break end
  end
  return root
end

-- Run `mvn test` for the buffer's module (nearest pom.xml), optionally
-- restricted to a surefire selector ("Class" or "Class#method").
-- With a selector it runs from the reactor root with -am, so sibling modules are built from the working
-- tree instead of coming from ~/.m2. Without one, -am would also run every sibling's tests, so it runs in
-- the module alone and uses the siblings last installed in ~/.m2.
---@param selector string | nil
local function run_test(selector)
  local module_dir = vim.fs.root(0, 'pom.xml')
  if not module_dir then
    vim.notify('No pom.xml found above ' .. vim.api.nvim_buf_get_name(0), vim.log.levels.ERROR)
    return
  end
  if not selector then return run_in_split({ mvn, 'test' }, module_dir) end

  local root = reactor_root(module_dir)
  local cmd = { mvn, 'test', '-Dtest=' .. selector }
  if root ~= module_dir then
    -- The siblings have no test matching the selector, which surefire otherwise treats as a failure
    vim.list_extend(cmd, { '-pl', vim.fs.relpath(root, module_dir), '-am', '-Dsurefire.failIfNoSpecifiedTests=false' })
  end
  run_in_split(cmd, root)
end

-- Keymaps are java-only: buffer-local, set on FileType (plus <leader>tl in the test split above)
vim.api.nvim_create_autocmd('FileType', {
  pattern = 'java',
  group = vim.api.nvim_create_augroup('java-test-keymaps', { clear = true }),
  callback = function(event)
    local map = function(keys, fn, desc) vim.keymap.set('n', keys, fn, { buffer = event.buf, desc = desc }) end

    map('<leader>tt', function()
      local method = enclosing_method()
      if not method then
        vim.notify('No enclosing method found', vim.log.levels.WARN)
        return
      end
      run_test(vim.fn.expand '%:t:r' .. '#' .. method)
    end, 'mvn test nearest [T]est method')

    map('<leader>tf', function() run_test(vim.fn.expand '%:t:r') end, 'mvn test current [F]ile')
    map('<leader>ta', function() run_test(nil) end, 'mvn test [A]ll in module')
    map('<leader>tl', rerun_last, 'mvn test re-run [L]ast')
  end,
})
