-- ============================================================================
-- LazyVim 引导（系统级配置 + 每用户插件）
--
-- 布局：
--   配置   /etc/xdg/nvim 或 ~/.config/nvim   root 所有、只读（个人 clone 时归自己）
--   插件   stdpath("data")/lazy              每个用户自己的，可写、可 :Lazy update
--   parser stdpath("data")/site              treesitter 编译产物
--
-- 为什么不用"全系统共享只读插件库"：
--   共享库要求 root 预装、普通用户无写权限。一旦安装中断（库里只剩 lazy.nvim），
--   所有用户的配置会整体加载失败（No specs found for module "lazyvim.plugins"），
--   而且只读导致它永远不会自愈。改成每用户插件后，首启自动装、坏了自己 restore 就能修。
-- ============================================================================

-- 本配置文件所在目录（= 配置根目录）。不能直接用 stdpath("config")：
-- 那对普通用户是 ~/.config/nvim —— 可能根本不存在，更不是这份配置。
-- 本文件路径是 <CONFIG_DIR>/lua/config/lazy.lua，所以往上退三级。
local CONFIG_DIR = vim.fn.fnamemodify(
  vim.fn.resolve(debug.getinfo(1, "S").source:sub(2)),
  ":h:h:h"
)

local uv = vim.uv or vim.loop
local DATA = vim.fn.stdpath("data")
local STATE = vim.fn.stdpath("state")

local function writable(path)
  return uv.fs_access(path, "W") == true
end

-- 插件库：永远在用户自己的数据目录里（可写、无需 root）。
-- NVIM_PLUGIN_ROOT 可临时指定别的位置（调试用）。
local PLUGIN_ROOT = vim.env.NVIM_PLUGIN_ROOT
if not PLUGIN_ROOT or PLUGIN_ROOT == "" then
  PLUGIN_ROOT = DATA .. "/lazy"
end
local SITE = DATA .. "/site"
vim.g.lazy_plugin_root = PLUGIN_ROOT

-- 锁文件：优先用配置目录里那份（仓库自带版本锁，所有机器一致）。
-- 配置目录只读时（系统级安装的普通用户）退到 state 目录，首次从配置目录复制一份，
-- 这样 :Lazy update 仍写得进去，也不会因为写失败弹错。
local LOCK_SRC = CONFIG_DIR .. "/lazy-lock.json"
local LOCKFILE = LOCK_SRC
if not writable(CONFIG_DIR) then
  vim.fn.mkdir(STATE, "p")
  LOCKFILE = STATE .. "/lazy-lock.json"
  if vim.fn.filereadable(LOCK_SRC) == 1 and vim.fn.filereadable(LOCKFILE) == 0 then
    vim.fn.writefile(vim.fn.readfile(LOCK_SRC), LOCKFILE)
  end
end

-- 镜像：GITHUB_MIRROR 不只是给引导用。设了它，本进程里所有 git 子进程
-- （lazy 装/更新插件、lazygit 等）都会把 github.com 改写到镜像，
-- 通过 GIT_CONFIG_* 环境变量实现，不写 ~/.gitconfig，退出即失效。
-- 慢链路上临时用：GITHUB_MIRROR=https://ghfast.top nvim
do
  local mirror = vim.env.GITHUB_MIRROR
  if mirror and mirror ~= "" and (vim.env.GIT_CONFIG_COUNT or "") == "" then
    mirror = mirror:gsub("/+$", "")
    vim.env.GIT_CONFIG_COUNT = "1"
    vim.env.GIT_CONFIG_KEY_0 = "url." .. mirror .. "/https://github.com/.insteadOf"
    vim.env.GIT_CONFIG_VALUE_0 = "https://github.com/"
  end
end

-- ---- 引导 lazy.nvim 本体（缺了就装到用户自己的目录）----
local lazypath = PLUGIN_ROOT .. "/lazy.nvim"

if not uv.fs_stat(lazypath) then
  vim.fn.mkdir(PLUGIN_ROOT, "p")

  -- 支持镜像：GITHUB_MIRROR=https://ghfast.top nvim
  local url = "https://github.com/folke/lazy.nvim.git"
  local mirror = vim.env.GITHUB_MIRROR
  if mirror and mirror ~= "" then
    url = (mirror:gsub("/+$", "")) .. "/" .. url
  end

  local out = vim.fn.system({ "git", "clone", "--filter=blob:none", "--branch=stable", url, lazypath })
  if vim.v.shell_error ~= 0 then
    vim.api.nvim_echo({
      { "克隆 lazy.nvim 失败：\n", "ErrorMsg" },
      { out, "WarningMsg" },
      { "\n可设镜像后重试：GITHUB_MIRROR=https://ghfast.top nvim\n", "WarningMsg" },
    }, true, {})
    return
  end
end

vim.opt.rtp:prepend(lazypath)

require("lazy").setup({
  -- 【顺序要求】LazyVim 在 lua/lazyvim/config/init.lua:217-247 会检查 import 顺序：
  --   1. lazyvim.plugins 必须排第一
  --   2. 所有 lazyvim.plugins.extras.* 必须排在它之后
  --   3. 自己的 plugins 必须排最后
  -- 违反就弹 "The order of your `lazy.nvim` imports is incorrect" 警告。
  --
  -- 踩过的坑：extras 原来写在 lua/plugins/extras.lua 里，由 `import = "plugins"`
  -- 带进来，extras 就落在 plugins 之后，每次启动都告警。
  -- 所以 extras 必须显式列在这里、且排在 `import = "plugins"` 之前；
  -- lua/plugins/extras.lua 现在只剩说明，返回空表。
  spec = {
    { "LazyVim/LazyVim", import = "lazyvim.plugins" },

    -- ---- LazyVim extras（必须全部在 plugins 之前）----
    -- 模糊查找
    { import = "lazyvim.plugins.extras.editor.telescope" },
    -- 文件树
    { import = "lazyvim.plugins.extras.editor.neo-tree" },
    -- 补全：nvim-cmp + cmp-nvim-lsp/path/buffer
    { import = "lazyvim.plugins.extras.coding.nvim-cmp" },
    -- 代码片段：LuaSnip
    { import = "lazyvim.plugins.extras.coding.luasnip" },
    -- 语言扩展
    { import = "lazyvim.plugins.extras.lang.go" },
    { import = "lazyvim.plugins.extras.lang.python" },
    { import = "lazyvim.plugins.extras.lang.json" },
    { import = "lazyvim.plugins.extras.lang.yaml" },
    -- 不启用 lang.docker：本机不写 Dockerfile，它会带来 hadolint 依赖和 dockerls

    -- 调试：断点 / 单步 / 变量面板（适配器由 lang.go / lang.python 挂上，
    -- 具体配置见 lua/plugins/dap.lua）
    { import = "lazyvim.plugins.extras.dap.core" },

    -- ---- 本机自定义插件（必须最后）----
    { import = "plugins" },
  },

  -- 插件目录：每个用户自己的 stdpath("data")/lazy
  root = PLUGIN_ROOT,

  -- 锁文件跟着配置目录走；配置目录只读时用 state 目录里那份（见上文）
  lockfile = LOCKFILE,

  defaults = {
    -- 自定义插件（配置目录下 lua/plugins/*.lua）保持启动加载，行为可预期
    lazy = false,
    version = false, -- 跟最新 git commit，插件作者普遍没维护 semver 发行版
  },

  install = {
    -- 首次启动自动装缺失插件；NVIM_NO_AUTOINSTALL=1 可临时关掉
    missing = vim.env.NVIM_NO_AUTOINSTALL ~= "1",
    colorscheme = { "tokyonight", "habamax" },
  },

  -- 并发克隆数：lazy 在 Linux 上默认不限并发，55 个仓库同时 clone 会被加速镜像
  -- 按 429 限流（实测一次挂掉 14 个，留下半截目录）。限到 3，可用 LAZY_CONCURRENCY 覆盖。
  concurrency = tonumber(vim.env.LAZY_CONCURRENCY or "") or 3,

  git = {
    -- lazy 默认 2 分钟超时，会把大仓库的 clone 直接砍断（含 LazyVim 本身）。
    -- 放到 10 分钟，慢链路也能装完。
    timeout = 600,
    -- 只取最新一次提交，避免拉取完整历史（本机链路上 16899 个对象会超时）
    filter = true,
  },

  -- 关掉每小时的更新检查：需要更新时手动 :Lazy update
  checker = { enabled = false },

  performance = {
    rtp = {
      reset = true,
      -- 显式保留配置目录：普通用户没有 ~/.config/nvim 时，
      -- stdpath("config") 会指向一个不存在的目录，/etc/xdg/nvim 会被丢掉，
      -- require("config.*") 和 import = "plugins" 就都找不到了。
      paths = { CONFIG_DIR, SITE },
      disabled_plugins = {
        "gzip",
        "tarPlugin",
        "tohtml",
        "tutor",
        "zipPlugin",
      },
    },
  },
})
