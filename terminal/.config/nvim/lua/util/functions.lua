-- Allow loading of local lua files in nvim
-- Primarily for DAP and maybe testing stuff
-- Hoping I can customise Ruff and other aggressive linters and checkers
--
-- nvim-dap-python and nvim-dap-go register adapter *functions*. Those pick the
-- project interpreter and start Delve as a server. Older .nvim/dap.lua files
-- replace them with static tables; put the functions back after each load.
local plugin_adapters = {}

local function capture_plugin_adapters()
  local ok, dap = pcall(require, "dap")
  if not ok or type(dap.adapters) ~= "table" then
    return
  end
  if type(dap.adapters.python) == "function" then
    plugin_adapters.python = dap.adapters.python
  end
  if type(dap.adapters.go) == "function" then
    plugin_adapters.go = dap.adapters.go
  end
end

local function restore_plugin_adapters()
  local ok, dap = pcall(require, "dap")
  if not ok or type(dap.adapters) ~= "table" then
    return
  end
  if plugin_adapters.python then
    dap.adapters.python = plugin_adapters.python
    dap.adapters.debugpy = plugin_adapters.python
  end
  if plugin_adapters.go then
    dap.adapters.go = plugin_adapters.go
  end
end

local function load_local_nvim_configs()
  local Path = vim.fn.getcwd() .. "/.nvim"
  local files = vim.fn.glob(Path .. "/*.lua", false, true)
  if #files == 0 then
    return
  end

  capture_plugin_adapters()
  for _, file in ipairs(files) do
    local ok, err = pcall(dofile, file)
    if not ok then
      vim.notify("Failed to load " .. file .. ": " .. err, vim.log.levels.ERROR)
    end
  end
  restore_plugin_adapters()
end

load_local_nvim_configs()

-- Auto-watcher for .nvim config changes
local function setup_nvim_config_watcher()
  local nvim_dir = vim.fn.getcwd() .. "/.nvim"

  -- Only set up watcher if .nvim directory exists
  if vim.fn.isdirectory(nvim_dir) == 0 then
    return
  end

  local group = vim.api.nvim_create_augroup("NvimConfigWatcher", { clear = true })

  -- Watch for file changes in .nvim directory
  vim.api.nvim_create_autocmd({ "BufWritePost" }, {
    group = group,
    pattern = vim.fn.getcwd() .. "/.nvim/*.lua",
    callback = function()
      vim.notify("Reloading .nvim configs...", vim.log.levels.INFO)
      load_local_nvim_configs()
      vim.notify("✓ .nvim configs reloaded", vim.log.levels.INFO)
    end,
    desc = "Auto-reload .nvim configs when saved",
  })

  -- Re-setup watcher when changing directories
  vim.api.nvim_create_autocmd({ "DirChanged" }, {
    group = group,
    callback = function()
      vim.schedule(function()
        setup_nvim_config_watcher()
      end)
    end,
    desc = "Setup .nvim config watcher for new directories",
  })
end

-- Enable watcher by default
setup_nvim_config_watcher()

-- Functions to make using DAP and adding custom files easier
local function ensure_dir(path)
  if vim.fn.isdirectory(path) == 0 then
    vim.fn.mkdir(path, "p")
  end
end

local function write_file(path, content)
  local file = io.open(path, "w")
  if file then
    file:write(content)
    file:close()
  end
end

local function append_file(path, content)
  local file = io.open(path, "a")
  if file then
    file:write(content)
    file:close()
  end
end

-- === 1. Create .nvim/ruff.lua for Conform ===
local function scaffold_ruff()
  ensure_dir(".nvim")
  local ruff_path = ".nvim/ruff.lua"

  if vim.fn.filereadable(ruff_path) == 1 then
    print("ruff.lua already exists")
    return
  end

  local content = [[
local ok, conform = pcall(require, "conform")
if not ok then return end

conform.setup({
  formatters_by_ft = {
    python = { "ruff_fix", "ruff_format" },
  },
  formatters = {
    ruff_fix = {
      command = "ruff",
      args = { "check", "--fix", "--ignore", "E501", "--stdin-filename", "$FILENAME", "-" },
      stdin = true,
    },
  },
})
]]
  write_file(ruff_path, content)
  print("Created .nvim/ruff.lua")
end

-- === 2. Append DAP Config ===
local function scaffold_dap(app_type, override)
  ensure_dir(".nvim")
  local dap_path = ".nvim/dap.lua"

  -- Nuxt 4 defaults to app/ as srcDir; older Vite/Vue/React setups use src/
  local web_root = vim.fn.isdirectory(vim.fn.getcwd() .. "/app") == 1 and "app" or "src"

  -- One config table, copied onto every filetype nvim-dap will actually query.
  local function insert_for(filetypes, fields)
    local quoted = {}
    for _, ft in ipairs(filetypes) do
      quoted[#quoted + 1] = string.format("%q", ft)
    end
    return string.format(
      [[
      do
        local config = {
%s
        }
        for _, ft in ipairs({ %s }) do
          dap.configurations[ft] = dap.configurations[ft] or {}
          table.insert(dap.configurations[ft], vim.deepcopy(config))
        end
      end]],
      fields,
      table.concat(quoted, ", ")
    )
  end

  -- Used when nvim-dap-python's adapter is not the one launching the session.
  -- VIRTUAL_ENV, then CONDA_PREFIX, then a venv in the project root.
  local python_path_fn = [[function()
          local function exe(root)
            if not root or root == "" then
              return nil
            end
            local candidate = root .. "/bin/python"
            if vim.fn.executable(candidate) == 1 then
              return candidate
            end
          end
          local found = exe(vim.env.VIRTUAL_ENV) or exe(vim.env.CONDA_PREFIX)
          if found then
            return found
          end
          local cwd = vim.fn.getcwd()
          for _, folder in ipairs({ ".venv", "venv" }) do
            found = exe(cwd .. "/" .. folder)
            if found then
              return found
            end
          end
        end]]

  local dap_configs = {
    django = [[
      dap.configurations.python = dap.configurations.python or {}
      table.insert(dap.configurations.python, {
        name = "Django Dev Server",
        type = "python",
        request = "launch",
        program = "${workspaceFolder}/manage.py",
        args = { "runserver", "--noreload", "0.0.0.0:8000" },
        django = true,
        justMyCode = false,
        pythonPath = ]] .. python_path_fn .. [[,
      })]],
    fastapi = [[
      dap.configurations.python = dap.configurations.python or {}
      table.insert(dap.configurations.python, {
        name = "FastAPI (uvicorn)",
        type = "python",
        request = "launch",
        module = "uvicorn",
        args = { "main:app", "--host", "0.0.0.0", "--port", "8000" },
        justMyCode = false,
        pythonPath = ]] .. python_path_fn .. [[,
      })]],
    -- nvim-dap-go already provides Debug, Debug Package, and Debug test.
    -- This entry is the same shape as its "Debug" config and does not replace
    -- the Delve adapter.
    go = [[
      dap.configurations.go = dap.configurations.go or {}
      table.insert(dap.configurations.go, {
        type = "go",
        name = "Debug main.go",
        request = "launch",
        program = "${file}",
      })]],
    laravel = [[
      table.insert(dap.configurations.php, {
        type = "php",
        request = "launch",
        name = "Listen for Xdebug",
        port = 9003,
        pathMappings = {
          ["/var/www/html"] = "${workspaceFolder}"
        }
      })]],
    typescript = function(port_override)
      -- port_override: an explicit port (from `:ScaffoldDap typescript 9230`).
      -- Otherwise read NODE_INSPECT_PORT at dap.lua load time, falling back to
      -- Node's --inspect default. Start the target with e.g.
      -- NODE_OPTIONS="--inspect=${NODE_INSPECT_PORT:-9229}" pnpm dev
      local port_expr = port_override or "(tonumber(vim.env.NODE_INSPECT_PORT) or 9229)"
      return insert_for(
        { "typescript", "typescriptreact", "javascriptreact" },
        string.format(
          [[
          type = "pwa-node",
          request = "attach",
          name = "Attach: dev server",
          port = %s,
          address = "localhost",
          cwd = "${workspaceFolder}",
          sourceMaps = true,
          protocol = "inspector",
          skipFiles = { "<node_internals>/**" },]],
          port_expr
        )
      )
    end,
    javascript = [[
      table.insert(dap.configurations.javascript, {
        type = "pwa-node",
        request = "launch",
        name = "Debug JavaScript File",
        program = "${file}",
        cwd = "${workspaceFolder}",
        runtimeExecutable = "node",
        sourceMaps = true,
        protocol = "inspector",
        skipFiles = { "<node_internals>/**" },
      })]],
    react = function(url_override)
      local url_expr = url_override and string.format("%q", url_override) or '"http://localhost:3000"'
      return insert_for(
        { "javascript", "typescript", "javascriptreact", "typescriptreact" },
        string.format(
          [[
          type = "pwa-chrome",
          name = "Attach to React (Vite or CRA)",
          request = "launch",
          url = %s,
          webRoot = "${workspaceFolder}/%s",
          sourceMaps = true,
          protocol = "inspector",
          skipFiles = { "<node_internals>/**" },]],
          url_expr,
          web_root
        )
      )
    end,
    -- :ScaffoldDap vue [url]
    -- Default is http://$NUXT_DEV_HOST:$PORT, or http://localhost:3000.
    -- A reverse-proxied site with no port needs the full URL:
    --   :ScaffoldDap vue http://whatanevent.test
    vue = function(url_override)
      local url_expr = url_override and string.format("%q", url_override)
        or '"http://" .. (vim.env.NUXT_DEV_HOST or "localhost") .. ":" .. (vim.env.PORT or "3000")'
      return insert_for(
        { "vue", "javascript", "typescript" },
        string.format(
          [[
          type = "pwa-chrome",
          name = "Attach to Vue",
          request = "launch",
          url = %s,
          webRoot = "${workspaceFolder}/%s",
          sourceMaps = true,
          protocol = "inspector",
          skipFiles = { "<node_internals>/**" },]],
          url_expr,
          web_root
        )
      )
    end,
    pytest = [[
      dap.configurations.python = dap.configurations.python or {}
      table.insert(dap.configurations.python, {
        name = "Debug Pytest",
        type = "python",
        request = "launch",
        module = "pytest",
        args = {},
        justMyCode = false,
        console = "integratedTerminal",
        pythonPath = ]] .. python_path_fn .. [[,
      })]],
    vitest = insert_for(
      { "javascript", "typescript", "javascriptreact", "typescriptreact", "vue" },
      [[
          type = "pwa-node",
          request = "launch",
          name = "Debug Vitest",
          cwd = "${workspaceFolder}",
          runtimeExecutable = "node",
          runtimeArgs = {
            "./node_modules/vitest/vitest.mjs",
            "run",
            "--inspect-brk",
            "--threads=false",
          },
          skipFiles = { "<node_internals>/**" },
          console = "integratedTerminal",
          internalConsoleOptions = "neverOpen",]]
    ),
    jest = insert_for(
      { "javascript", "typescript", "javascriptreact", "typescriptreact" },
      [[
          type = "pwa-node",
          request = "launch",
          name = "Debug Jest",
          runtimeExecutable = "node",
          runtimeArgs = {
            "./node_modules/jest/bin/jest.js",
            "--runInBand",
          },
          cwd = "${workspaceFolder}",
          console = "integratedTerminal",
          internalConsoleOptions = "neverOpen",
          skipFiles = { "<node_internals>/**" },]]
    ),
    -- :ScaffoldDap zig [binary-name]
    -- binary-name is relative to zig-out/bin. Without it, launch asks for a path.
    -- Build in the default Debug mode first. If locals are empty, compile with -fllvm.
    zig = function(bin_override)
      local program = bin_override and string.format("%q", "${workspaceFolder}/zig-out/bin/" .. bin_override)
        or [[function()
        return vim.fn.input("Path to executable: ", vim.fn.getcwd() .. "/zig-out/bin/", "file")
      end]]
      return string.format(
        [[
      table.insert(dap.configurations.zig, {
        name = "Launch Zig binary",
        type = "codelldb",
        request = "launch",
        program = %s,
        cwd = "${workspaceFolder}",
        stopOnEntry = false,
      })]],
        program
      )
    end,
    -- Compiles the current file with LLVM debug info, then launches it.
    zigfile = [[
      table.insert(dap.configurations.zig, {
        name = "Debug current Zig file",
        type = "codelldb",
        request = "launch",
        cwd = "${workspaceFolder}",
        stopOnEntry = false,
        program = function()
          local src = vim.fn.expand("%:p")
          local out = vim.fn.getcwd() .. "/zig-out/bin/" .. vim.fn.fnamemodify(src, ":t:r")
          vim.fn.mkdir(vim.fn.fnamemodify(out, ":h"), "p")
          local result = vim.fn.system({
            "zig", "build-exe", src,
            "-fllvm", "-fno-strip", "-ODebug",
            "-femit-bin=" .. out,
          })
          if vim.v.shell_error ~= 0 then
            vim.notify(result, vim.log.levels.ERROR)
            return
          end
          return out
        end,
      })]],
    -- Compiles the current file's tests without running them, then launches the test binary.
    zigtest = [[
      table.insert(dap.configurations.zig, {
        name = "Debug Zig test (current file)",
        type = "codelldb",
        request = "launch",
        cwd = "${workspaceFolder}",
        stopOnEntry = false,
        program = function()
          local src = vim.fn.expand("%:p")
          local out = vim.fn.getcwd() .. "/zig-out/bin/dap-test"
          vim.fn.mkdir(vim.fn.fnamemodify(out, ":h"), "p")
          -- Zig 0.16's test runner rejects runtime filters. --test-filter is compile-time.
          local filter = vim.fn.input("Test filter (blank for all): ")
          local cmd = {
            "zig", "test", src,
            "--test-no-exec",
            "-fllvm", "-fno-strip", "-ODebug",
            "-femit-bin=" .. out,
          }
          if filter ~= "" then
            table.insert(cmd, "--test-filter")
            table.insert(cmd, filter)
          end
          local result = vim.fn.system(cmd)
          if vim.v.shell_error ~= 0 then
            vim.notify(result, vim.log.levels.ERROR)
            return
          end
          return out
        end,
      })]],
    -- :ScaffoldDap elixir [test/some_test.exs]
    -- ElixirLS interprets Elixir. It does not debug NIFs. requireFiles is what
    -- makes test modules debuggable. Umbrella apps need projectDir pointed at
    -- the mix.exs that owns the code under the breakpoint.
    elixir = function(file_override)
      local task_args = '{ "--trace" }'
      if file_override then
        task_args = string.format('{ "--trace", %s }', string.format("%q", file_override))
      end
      return string.format(
        [[
      table.insert(dap.configurations.elixir, {
        type = "mix_task",
        name = "mix test",
        request = "launch",
        task = "test",
        taskArgs = %s,
        startApps = true,
        projectDir = "${workspaceFolder}",
        requireFiles = {
          "test/**/test_helper.exs",
          "test/**/*_test.exs",
        },
      })]],
        task_args
      )
    end,
    -- phx.server returns while the node keeps running, so the session must stay up.
    -- Auto-interpreting every module makes Phoenix too slow to use; set a breakpoint
    -- in the module you care about, or add debugInterpretModulesPatterns.
    phoenix = [[
      table.insert(dap.configurations.elixir, {
        type = "mix_task",
        name = "Phoenix server",
        request = "launch",
        task = "phx.server",
        projectDir = "${workspaceFolder}",
        exitAfterTaskReturns = false,
        debugAutoInterpretAllModules = false,
        env = { MIX_ENV = "dev" },
      })]],
  }

  -- Injected into a new dap.lua, and into an existing one the first time a
  -- language that needs them is scaffolded. codelldb is the Mason build Rust
  -- already installed; ElixirLS 0.31 ships debug_adapter.sh beside the LSP.
  local codelldb_adapter = [[
if not dap.adapters.codelldb then
  dap.adapters.codelldb = {
    type = "server",
    port = "${port}",
    executable = {
      command = vim.fn.stdpath("data") .. "/mason/bin/codelldb",
      args = {
        "--port",
        "${port}",
        "--liblldb",
        vim.fn.stdpath("data")
          .. "/mason/packages/codelldb/extension/lldb/lib/liblldb."
          .. (vim.fn.has("macunix") == 1 and "dylib" or "so"),
      },
    },
  }
end

dap.configurations.zig = dap.configurations.zig or {}
]]

  local mix_task_adapter = [[
if not dap.adapters.mix_task then
  dap.adapters.mix_task = {
    type = "executable",
    command = vim.fn.stdpath("data") .. "/mason/packages/elixir-ls/debug_adapter.sh",
    args = {},
  }
end

dap.configurations.elixir = dap.configurations.elixir or {}
dap.configurations.eelixir = dap.configurations.elixir
dap.configurations.heex = dap.configurations.elixir
]]

  local extra_adapters = {
    zig = { marker = "dap.adapters.codelldb", snippet = codelldb_adapter },
    zigfile = { marker = "dap.adapters.codelldb", snippet = codelldb_adapter },
    zigtest = { marker = "dap.adapters.codelldb", snippet = codelldb_adapter },
    elixir = { marker = "dap.adapters.mix_task", snippet = mix_task_adapter },
    phoenix = { marker = "dap.adapters.mix_task", snippet = mix_task_adapter },
  }

  if not app_type then
    print("Usage: :ScaffoldDap <type> [port|url|binary|test-file]")
    return
  end

  local raw = dap_configs[app_type]
  if not raw then
    local names = vim.tbl_keys(dap_configs)
    table.sort(names)
    print("Unsupported app type: " .. app_type .. ". Try: " .. table.concat(names, ", "))
    return
  end

  local content = type(raw) == "function" and raw(override) or raw

  -- Add base adapter section if new file
  if vim.fn.filereadable(dap_path) == 0 then
    local base = [[
local dap = require("dap")

-- Leave adapters that nvim-dap-python and nvim-dap-go already registered.
-- Theirs are functions: Python resolves the project interpreter, Go starts
-- Delve as a server. A static table here used to replace both.
if not dap.adapters.python then
  dap.adapters.python = {
    type = "executable",
    command = vim.fn.stdpath("data") .. "/mason/packages/debugpy/venv/bin/python",
    args = { "-m", "debugpy.adapter" },
  }
end

if not dap.adapters["pwa-node"] then
  dap.adapters["pwa-node"] = {
    type = "server",
    host = "localhost",
    port = "${port}",
    executable = {
      command = "node",
      args = { vim.fn.stdpath("data") .. "/mason/packages/js-debug-adapter/js-debug/src/dapDebugServer.js", "${port}" },
    },
  }
end

if not dap.adapters["pwa-chrome"] then
  dap.adapters["pwa-chrome"] = {
    type = "server",
    host = "localhost",
    port = "${port}",
    executable = {
      command = "node",
      args = { vim.fn.stdpath("data") .. "/mason/packages/js-debug-adapter/js-debug/src/dapDebugServer.js", "${port}" },
    },
  }
end

if not dap.adapters.go then
  dap.adapters.go = {
    type = "server",
    port = "${port}",
    executable = {
      command = vim.fn.stdpath("data") .. "/mason/bin/dlv",
      args = { "dap", "-l", "127.0.0.1:${port}" },
    },
  }
end

if not dap.adapters.php then
  dap.adapters.php = {
    type = "executable",
    command = "node",
    args = { vim.fn.stdpath("data") .. "/mason/packages/php-debug-adapter/extension/out/phpDebug.js" },
  }
end

dap.configurations = dap.configurations or {}
dap.configurations.python = dap.configurations.python or {}
dap.configurations.javascript = dap.configurations.javascript or {}
dap.configurations.typescript = dap.configurations.typescript or {}
dap.configurations.go = dap.configurations.go or {}
dap.configurations.php = dap.configurations.php or {}
]]
    write_file(dap_path, base .. "\n" .. codelldb_adapter .. "\n" .. mix_task_adapter .. "\n" .. content .. "\n")
    print("Created dap.lua with " .. app_type .. " config")
  else
    local prelude = ""
    local extra = extra_adapters[app_type]
    if extra then
      local existing = table.concat(vim.fn.readfile(dap_path), "\n")
      if not existing:find(extra.marker, 1, true) then
        prelude = extra.snippet .. "\n"
      end
    end
    append_file(dap_path, "\n" .. prelude .. content .. "\n")
    print("Appended " .. app_type .. " config to dap.lua")
  end
end

-- Load user commands
require("util.commands")

return {
  scaffold_ruff = scaffold_ruff,
  scaffold_dap = scaffold_dap,
  reload_local_configs = load_local_nvim_configs,
  setup_watcher = setup_nvim_config_watcher,
}
