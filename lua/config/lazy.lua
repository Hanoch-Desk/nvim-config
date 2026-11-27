-- LazyVim 引导 + 插件库解析
-- ---------------------------------------------------------------------------
-- 同一份配置，自动适配两种机器，不用改任何东西：
--   A) 系统级（本机现状）：/etc/xdg/nvim 作为配置，/usr/local/share/nvim/lazy
--      作为全系统共享的只读插件库，插件由管理员装一次、所有人复用。
--   B) 个人级（把本仓库 clone 到 ~/.config/nvim 的机器）：
--      共享库不存在或是个不可写的空目录 → 自动退回 stdpath("data")/lazy
--      （~/.local/share/nvim/lazy），插件按用户自己装，lazy 的自动安装也放开。
-- 判断顺序：共享库里已有 lazy.nvim → 复用；否则共享库可写 → 就地装；
-- 否则 → 回退个人目录。详见下方三级判断的注释。
-- ---------------------------------------------------------------------------
local SHARED_ROOT = "/usr/local/share/nvim/lazy"      -- A 形态：插件（root 所有）
local SYSTEM_SITE = "/usr/local/share/nvim/site"      -- A 形态：treesitter parser / queries

-- 本配置文件所在目录（= 配置根目录）。不能直接用 stdpath("config")：
-- 那对普通用户是 ~/.config/nvim —— 一个可能根本不存在、更不是本配置的目录。
-- 本文件路径是 <CONFIG_DIR>/lua/config/lazy.lua，所以往上退三级。
local CONFIG_DIR = vim.fn.fnamemodify(
  vim.fn.resolve(debug.getinfo(1, "S").source:sub(2)),
  ":h:h:h"
)

local uv = vim.uv or vim.loop

-- 目录存在且可读（fs_access 对不存在的路径返回 nil，用 == true 兜住）
local function usable_dir(path)
  local st = uv.fs_stat(path)
  return st ~= nil and st.type == "directory" and uv.fs_access(path, "R") == true
end

-- NVIM_PLUGIN_ROOT 可强制指定插件库位置（调试用；平时不用管）
local forced_root = vim.env.NVIM_PLUGIN_ROOT
local candidate = forced_root or SHARED_ROOT

-- 三级判断（按顺序，第一个成立的就用）：
--   1. 候选目录里已经有 lazy.nvim 本体
--        → 说明这是一套装好的插件库，直接复用。
--          只读也没关系（本机普通用户就是这种情况），这正是「全系统共享」的意义。
--   2. 候选目录可读且可写
--        → 空目录但能装，就地装进去。
--   3. 其余情况（目录不存在 / 只读且是空的 / 没有权限）
--        → 回退到个人目录 stdpath("data")/lazy，lazy 自己装插件。
--   第 3 条就是「不能写就回退」：既避免了普通用户看到一片报错，
--   也避免了把共享库当成个人库去写。
local has_lazynvim = uv.fs_stat(candidate .. "/lazy.nvim") ~= nil
local can_read = usable_dir(candidate)
local can_write = can_read and uv.fs_access(candidate, "W") == true

local PLUGIN_ROOT, writable, mode
if has_lazynvim then
  PLUGIN_ROOT, writable, mode = candidate, can_write, "shared"
elseif can_write then
  PLUGIN_ROOT, writable, mode = candidate, true, "shared-fresh"
else
  PLUGIN_ROOT = vim.fn.stdpath("data") .. "/lazy"
  writable, mode = true, "personal"
end

-- 想让普通用户也用上共享库：把本机共享库路径给 NVIM_PLUGIN_ROOT 就行
vim.g.lazy_plugin_root = PLUGIN_ROOT
vim.g.lazy_plugin_mode = mode

-- 锁文件永远跟着配置文件走，这样两种形态下都是「配置仓库自带版本锁」
local LOCKFILE = CONFIG_DIR .. "/lazy-lock.json"

-- ---------------------------------------------------------------------------
-- 共享 site 目录（treesitter parser / queries）：只有 A 形态且目录存在时才挂。
-- 默认已经在 rtp 上（$XDG_DATA_DIRS=/usr/local/share:/usr/share），
-- 这里显式补一次，防止个别用户改了 XDG_DATA_DIRS 后 parser 找不到。
-- ---------------------------------------------------------------------------
local has_system_site = usable_dir(SYSTEM_SITE)
if has_system_site then
  vim.opt.rtp:append(SYSTEM_SITE)
end

local lazypath = PLUGIN_ROOT .. "/lazy.nvim"

if not uv.fs_stat(lazypath) then
  if not writable then
    -- 兜底：走到这里说明既没装好 lazy.nvim、又没有写权限（正常不会出现，
    -- 因为三级判断里「不可写」一律回退个人目录）。留个明确报错，免得静默失败。
    vim.api.nvim_echo({
      { "插件目录不可写且 lazy.nvim 缺失：", "ErrorMsg" },
      { PLUGIN_ROOT .. "\n", "WarningMsg" },
      { "请让管理员执行：sudo bash <本配置目录>/install.sh\n", "WarningMsg" },
      { "或临时用个人目录：NVIM_PLUGIN_ROOT=$HOME/.local/share/nvim/lazy nvim\n", "WarningMsg" },
    }, true, {})
    return
  end
  vim.fn.mkdir(PLUGIN_ROOT, "p")
  local out = vim.fn.system({
    "git", "clone", "--filter=blob:none", "--branch=stable",
    "https://github.com/folke/lazy.nvim.git", lazypath,
  })
  if vim.v.shell_error ~= 0 then
    vim.api.nvim_echo({
      { "克隆 lazy.nvim 失败：\n", "ErrorMsg" },
      { out, "WarningMsg" },
    }, true, {})
    return
  end
end

vim.opt.rtp:prepend(lazypath)

-- ---- 解析成功后按形态组装 rtp ----
-- lazy 默认会把 runtimepath reset 成
--   { stdpath("config"), stdpath("data")/site, lazy, VIMRUNTIME, lib, stdpath("config")/after }
-- 对"没有个人配置"的用户，stdpath("config") 是 ~/.config/nvim（不存在），
-- 于是 /etc/xdg/nvim 被整个丢掉 —— require("config.*") 和 import = "plugins"
-- 都会找不到文件，LazyVim 只加载核心插件。所以这里把配置目录显式加回去。
local rtp_paths = { CONFIG_DIR }
if has_system_site then
  table.insert(rtp_paths, SYSTEM_SITE)
end
if mode == "personal" then
  -- 个人形态：把个人 site 也带上（treesitter 编译出的 parser 落在那里）
  table.insert(rtp_paths, vim.fn.stdpath("data") .. "/site")
end

require("lazy").setup({
  -- 【顺序要求】LazyVim 在 lua/lazyvim/config/init.lua:217-247 会检查 import 顺序：
  --   1. lazyvim.plugins 必须排第一
  --   2. 所有 lazyvim.plugins.extras.* 必须排在它之后
  --   3. 自己的 plugins 必须排最后
  -- 违反就弹 "The order of your `lazy.nvim` imports is incorrect" 警告。
  --
  -- 踩过的坑：extras 原来写在 lua/plugins/extras.lua 里，由 `import = "plugins"`
  -- 带进来。那样 spec.modules 的顺序变成
  --   lazyvim.plugins, ..., plugins, extras.*
  -- extras 落在 plugins 之后 → 每次启动都告警。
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
    { import = "lazyvim.plugins.extras.lang.docker" },

    -- ---- 本机自定义插件（必须最后）----
    { import = "plugins" },
  },

  -- 插件目录：A 形态是全系统共享只读库，B 形态是个人数据目录
  root = PLUGIN_ROOT,

  -- 锁文件放在配置目录里：A 形态所有用户版本一致且改不动，B 形态随配置仓库走
  lockfile = LOCKFILE,

  defaults = {
    -- 自定义插件（配置目录下 lua/plugins/*.lua）保持启动加载，行为可预期
    lazy = false,
    version = false, -- 跟最新 git commit，插件作者普遍没维护 semver 发行版
  },

  install = {
    -- A 形态的普通用户没有写权限，禁止 lazy 尝试 clone（否则每次启动报错）；
    -- root 运行时 writable=true，可以正常 :Lazy install。
    -- B 形态 writable 恒为 true，首次启动自动装插件。
    -- 设 NVIM_NO_AUTOINSTALL=1 可临时关闭自动安装（安装脚本预克隆时用）
    missing = writable and vim.env.NVIM_NO_AUTOINSTALL ~= "1",
    colorscheme = { "tokyonight", "habamax" },
  },

  git = {
    -- lazy 默认 2 分钟超时，会把大仓库的 clone 直接砍断（含 LazyVim 本身）。
    -- 放到 10 分钟，慢链路也能装完。
    timeout = 600,
    -- 只取最新一次提交，避免拉取完整历史（本机链路上 16899 个对象会超时）
    filter = true,
  },

  -- 关掉每小时的更新检查：共享库由管理员统一升级，各用户不必各自轮询 GitHub
  checker = { enabled = false },

  performance = {
    rtp = {
      reset = true,
      paths = rtp_paths,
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
