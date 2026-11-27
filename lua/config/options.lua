-- ============================================================================
-- 系统级选项 —— /etc/xdg/nvim/lua/config/options.lua
-- 在 lazy.nvim 启动前加载。所有用户共享。
--
-- 说明：这份文件把旧 /etc/xdg/nvim/init.lua（10KB 手写配置）里所有
--       LazyVim 未提供的设置原样保留下来，避免换配置后手感突变。
--       LazyVim 已有的默认值不重复设置（见 :help lazyvim-options）。
-- ============================================================================
local opt = vim.opt
local g = vim.g

-- ---------- 旧配置保留：继续用 telescope 做查找器、nvim-cmp 做补全、neo-tree 做文件树 ----------
-- LazyVim 在三组组件上各有一个"默认值"竞争（见 lazyvim/config/init.lua get_defaults）：
--   picker   : snacks → fzf → telescope
--   cmp      : blink.cmp → nvim-cmp
--   explorer : snacks → neo-tree
-- 留成 "auto" 时会选中 snacks / blink.cmp —— 旧配置里没有这些，
-- 而且更糟：一旦 snacks 被选为默认，框架会把我们显式 import 的
-- lazyvim.plugins.extras.editor.neo-tree 判为"已禁用"，直接丢掉这条 import，
-- 结果 neo-tree 根本不加载、<leader>e 无效。
-- 所以三处都显式锁成旧配置用的组件。
g.lazyvim_picker = "telescope"
g.lazyvim_cmp = "nvim-cmp"
g.lazyvim_explorer = "neo-tree"

-- ---------- Python LSP 用 basedpyright（不用 pyright） ----------
-- LazyVim 的 lang.python extra 在 lua/lazyvim/plugins/extras/lang/python.lua:9 写的是
--   local lsp = vim.g.lazyvim_python_lsp or "pyright"
-- 而第 57 行会对 {"pyright","basedpyright","ruff","ruff_lsp",ruff,lsp} 逐个
--   opts.servers[server].enabled = server == lsp or server == ruff
-- 所以在没设这个变量时 pyright 被启用、basedpyright 被禁用。
-- 本机系统里装的只有 basedpyright（npm -g /usr/bin/basedpyright），
-- 不设的话 nvim 会去起一个根本不存在的 pyright 进程。
g.lazyvim_python_lsp = "basedpyright"
g.lazyvim_python_ruff = "ruff"

-- ---------- 旧配置保留：缩进用 4 空格（LazyVim 默认是 2） ----------
-- 只写与 LazyVim 默认值不同的项。expandtab 两边都是 true，故不再重复设置。
opt.tabstop = 4
opt.shiftwidth = 4
opt.softtabstop = 4

-- ---------- 旧配置保留：搜索行为 ----------
opt.hlsearch = false -- 不常驻高亮（Vim 默认开，LazyVim 未改，这里是真覆盖）
opt.incsearch = true -- 边输边定位（Vim/Neovim 默认关，真覆盖）
-- ignorecase / smartcase 与 LazyVim 默认一致（config/options.lua:78、:98），不重复设置。

-- ---------- 旧配置保留：文件与撤销 ----------
opt.swapfile = false -- 不生成 .swp（Vim 默认开；/mnt/c 下尤其重要）
opt.background = "dark"
-- undofile 与 LazyVim 默认一致（config/options.lua:109）；backup 本就默认关，均不重复设置。

-- ---------- 旧配置保留：响应速度 ----------
opt.updatetime = 250 -- LazyVim 默认 200，沿用旧配置
opt.timeoutlen = 400 -- which-key 弹窗延迟，LazyVim 默认 300

-- ---------- 旧配置保留：滚动留白 ----------
opt.scrolloff = 8 -- LazyVim 默认 4
-- sidescrolloff 与 LazyVim 默认一致（config/options.lua:96），不重复设置。

-- ---------- 旧配置保留：关闭 netrw（LazyVim 默认仍加载） ----------
-- LazyVim 已经禁用 gzip/tar/tohtml/tutor/zip，这里补上 netrwPlugin
g.loaded_netrwPlugin = 1
g.loaded_netrw = 1

-- ---------- WSL 剪贴板 ----------
-- WSLg + wl-copy/xsel 已装，可与 Windows 剪贴板双向互通（旧配置一致）。
-- 保留 LazyVim 原本的 SSH 保护（config/options.lua:57）：从 ssh 连进来的会话
-- 置空，避免 yank 去连不存在的远端剪贴板而在超时后卡住。
-- 若本地 yank 仍卡顿，整行改成 opt.clipboard = ""。
opt.clipboard = vim.env.SSH_CONNECTION and "" or "unnamedplus"

-- ---------- 其它 ----------
-- Go 项目按 gofmt 习惯用 tab；LazyVim 没有内置 ftplugin 覆盖，交给 gopls 处理
g.markdown_recommended_style = 0 -- 保留旧配置的 markdown 缩进行为
