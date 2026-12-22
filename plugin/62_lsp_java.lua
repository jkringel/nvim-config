-- [[ Java (nvim-jdtls) ]]
-- jdtls is started per-buffer by nvim-jdtls (not via vim.lsp.enable), so it needs its own attach

vim.pack.add { 'https://github.com/mfussenegger/nvim-jdtls' }
vim.api.nvim_create_autocmd('FileType', {
  pattern = 'java',
  group = vim.api.nvim_create_augroup('jdtls-start', { clear = true }),
  callback = function()
    local jdtls = require 'jdtls'
    -- Root at the repo, not the nearest module pom: in multi-module Maven projects one
    -- jdtls instance must own every module, or cross-module requests fail with
    -- "Given URI does not belong to any Java project".
    local root_dir = vim.fs.root(0, { '.git', 'mvnw', 'gradlew' }) or vim.fn.getcwd()
    local workspace_dir = vim.fn.stdpath 'cache' .. '/jdtls-workspace/' .. vim.fn.fnamemodify(root_dir, ':p:gs?/?-?')

    -- java-debug is a jdtls plugin, not a standalone adapter: jdtls loads this jar as a bundle and serves
    -- DAP through it. `setup_dap` in on_attach registers the resulting `java` adapter with nvim-dap.
    -- The jar ships in the vscode-java-debug extension (0.59.0 installed). To update, replace it:
    --   rm -f ~/.local/share/nvim/java-debug/*.jar
    --   curl -fsSL -o /tmp/java-debug.vsix https://open-vsx.org/api/vscjava/vscode-java-debug/<version>/file/vscjava.vscode-java-debug-<version>.vsix
    --   unzip -j /tmp/java-debug.vsix 'extension/server/*.jar' -d ~/.local/share/nvim/java-debug
    local bundles = vim.fn.glob(vim.fn.stdpath 'data' .. '/java-debug/com.microsoft.java.debug.plugin-*.jar', true, true)

    -- The Eclipse formatter profile our builds run through Spotless. To install or update it, extract it from
    -- the formatter jar that the base POM's spotless-maven-plugin depends on:
    --   unzip -p <formatter jar> '*/base-style.xml' > ~/.local/share/nvim/java-format/style.xml
    local style_file = vim.fn.stdpath 'data' .. '/java-format/style.xml'

    jdtls.start_or_attach {
      cmd = {
        'jdtls',
        '--java-executable',
        -- brew's openjdk is jdtls's declared dependency, so it tracks whatever Java the bottle needs
        -- (1.63.0 requires 25+; pinning temurin-21 here made it exit at startup)
        '/opt/homebrew/opt/openjdk/bin/java',
        '-data',
        workspace_dir,
      },
      root_dir = root_dir,
      capabilities = require('blink.cmp').get_lsp_capabilities(),
      init_options = { bundles = bundles },
      settings = {
        java = {
          -- Limit workspace symbols, references, and call hierarchy to project sources. With the default
          -- (`all`), short workspace-symbol queries also match every type in the Maven JARs and JDK.
          search = { scope = 'projectOnly' },
          -- Off without the style file, rather than formatting with Eclipse's defaults
          format = { enabled = vim.uv.fs_stat(style_file) ~= nil, settings = { url = vim.uri_from_fname(style_file) } },
          configuration = {
            -- The services target Java 11 (the IntelliJ run configs pin JRE 11) but jdtls runs on brew's openjdk (cmd above).
            -- Without this mapping the JavaSE-11 execution environment falls back to that JDK and debug
            -- launches would start the app on the wrong JDK.
            runtimes = {
              { name = 'JavaSE-11', path = '/Library/Java/JavaVirtualMachines/temurin-11.jdk/Contents/Home', default = true },
              { name = 'JavaSE-21', path = '/Library/Java/JavaVirtualMachines/temurin-21.jdk/Contents/Home' },
            },
          },
        },
      },
      on_attach = function()
        require('jdtls').setup_dap { hotcodereplace = 'auto' }
        -- setup_dap also registers a provider that scans the workspace for main classes on every
        -- dap.continue(). On our multi-module repos it blows its 2s budget ("Discovering main classes
        -- took too long") and would only duplicate the IntelliJ configs, so drop it.
        require('dap').providers.configs['jdtls'] = nil
      end,
    }
  end,
})
