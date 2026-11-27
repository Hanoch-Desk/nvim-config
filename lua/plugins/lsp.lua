-- LSP：全部使用「系统级安装好的二进制」，不走 mason 的 per-user 下载
--
-- 为什么 mason = false：
--   mason 会把 LSP 装到 ~/.local/share/nvim/mason（每个用户各一份，几百 MB × 18 人）。
--   本机已经把服务器装到 /usr/local/bin 和 /opt 下，所有用户共享同一份。
--   mason = false 让 LazyVim 直接用 PATH 上的可执行文件，并跳过 mason 的自动安装。
--
-- 为什么用 opts = function(_, opts) 而不是 opts = {...}：
--   LazyVim 的 nvim-lspconfig spec 本身是 opts = function() ... end，会产出
--   diagnostics / inlay_hints / codelens / folds / format / servers["*"] 等默认值。
--   如果这里直接写 table，lazy.nvim 的合并逻辑会把函数结果整个替换掉，
--   LazyVim 的 config 函数读 opts.diagnostics.virtual_text 时就会 nil 报错，
--   结果所有 server 都没被 vim.lsp.config 注册。必须接收并修改传入的 opts。
return {
  {
    "neovim/nvim-lspconfig",
    opts = function(_, opts)
      opts.servers = opts.servers or {}

      -- Go：系统 /usr/local/bin/gopls（go1.27 已装）
      opts.servers.gopls = {
        mason = false,
        settings = {
          gopls = {
            analyses = { unusedparams = true, shadow = true },
            staticcheck = true,
            completeUnimported = true,
            usePlaceholders = true,
            gofumpt = true,
          },
        },
      }

      -- Lua：/usr/local/bin/lua-language-server（包装脚本）
      --
      -- 注意 --logpath：LuaLS 默认把日志/缓存写到自身安装目录下的 log/ 与 cache/，
      -- 而 /opt/lua-language-server 是 root 所有、普通用户只读，会直接崩：
      --   create_directories: "/opt/lua-language-server/log/cache/<pid>": Permission denied
      -- 所以必须显式把 logpath 指到每个用户自己的 state 目录。
      -- 用 vim.fn.stdpath("state") 可以让 18 个用户各自独立、互不干扰。
      opts.servers.lua_ls = {
        mason = false,
        cmd = function(dispatchers, config)
          return vim.lsp.rpc.start({
            "lua-language-server",
            "--logpath=" .. vim.fn.stdpath("state") .. "/lua-language-server",
          }, dispatchers, {
            cwd = config.root_dir,
            env = vim.fn.environ(),
          })
        end,
        settings = {
          Lua = {
            runtime = { version = "LuaJIT" },
            diagnostics = { globals = { "vim" } },
            workspace = {
              library = vim.api.nvim_get_runtime_file("", true),
              checkThirdParty = false,
            },
            telemetry = { enable = false },
            format = { enable = true },
          },
        },
      }

      -- Python：/usr/bin/basedpyright（npm 全局装的）
      opts.servers.basedpyright = {
        mason = false,
        settings = {
          basedpyright = {
            analysis = {
              typeCheckingMode = "standard",
              autoSearchPaths = true,
              useLibraryCodeForTypes = true,
            },
          },
        },
      }

      -- Python lint/format：/usr/local/bin/ruff
      opts.servers.ruff = { mason = false }

      -- Bash：/usr/bin/bash-language-server
      opts.servers.bashls = { mason = false }

      -- JSON / YAML / Dockerfile / Markdown
      opts.servers.jsonls = { mason = false }
      opts.servers.yamlls = { mason = false }
      opts.servers.dockerls = { mason = false }
      opts.servers.marksman = { mason = false }

      return opts
    end,
  },
}