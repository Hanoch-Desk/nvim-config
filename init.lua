-- ============================================================================
-- 系统级 Neovim 配置（LazyVim + Flash + which-key）——/etc/xdg/nvim/init.lua
-- 所有用户共享；root 所有，普通用户只读。
--
-- 加载规则（见 :help starting）：
--   * 用户自己有 ~/.config/nvim/init.lua 时，本文件【不会】被加载（取第一个存在的）。
--   * 用户没有自己的配置时，才回退到这里 —— 这就是"系统默认配置"。
--   * 想用旧的手写配置：命令 `nvim-classic`（NVIM_APPNAME=nvim-classic）。
--
-- 插件库（root 只读）：/usr/local/share/nvim/lazy
-- 升级：sudo -i，然后 `nvim -u /etc/xdg/nvim/init.lua` → :Lazy update → :TSUpdate
-- ============================================================================

-- 自定位：无论通过 /etc/xdg/nvim/init.lua 还是 `-u` 显式指定加载，
-- 都把本配置目录补进 runtimepath，保证 require("config.*") 与 import = "plugins" 可用。
do
  local src = debug.getinfo(1, "S").source:sub(2)
  local dir = vim.fn.fnamemodify(vim.fn.resolve(src), ":p:h")
  if not (vim.o.runtimepath .. ","):find(dir .. ",", 1, true) then
    vim.opt.runtimepath:append(dir)
  end
end

require("config.lazy")
