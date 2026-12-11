-- ============================================================================
-- 系统级键位 —— /etc/xdg/nvim/lua/config/keymaps.lua
-- 旧配置里的键位全部保留（见文件末尾对照表）。
-- 与 LazyVim 默认重复的（<C-h/j/k/l>、<A-j/k> 移行、</> 缩进、gd/gr/K 等）不再重绑。
-- ============================================================================
local map = vim.keymap.set

-- ---------- 旧配置保留：保存 / 退出 ----------
-- 注意：LazyVim 把 <leader>w 当作「窗口」分组(<leader>wd/<leader>ww...)。
-- 这里按旧配置绑成「保存」，窗口子键仍然可用，只是分组标题不再显示。
-- 想换回 LazyVim 语义：删掉下面这行即可。
map("n", "<leader>w", "<cmd>write<cr>", { desc = "保存" })
map("n", "<leader>Q", "<cmd>qa!<cr>", { desc = "强制退出全部" })

-- ---------- 旧配置保留：清搜索高亮 ----------
-- 注意：这里【不再】绑 <esc>。LazyVim config/keymaps.lua:52-57 已对
-- {"i","n","s"} 绑了 expr 版 <esc>，会同时做「清高亮 + 跳出 snippet + 回 normal」，
-- 自己再绑一条只会覆盖掉 snippet_stop 的能力，是负收益。
map("n", "<leader>h", "<cmd>nohlsearch<cr>", { desc = "清高亮" })
-- <leader>ur 是 LazyVim 原生的「重绘 / 清高亮 / diff 更新」键，保持不覆盖。

-- ---------- 旧配置保留：窗口大小（<C-h/j/k/l> 切窗口 LazyVim 已有，不重复） ----------
map("n", "<C-Up>", "<cmd>resize +2<cr>", { desc = "窗口 增高" })
map("n", "<C-Down>", "<cmd>resize -2<cr>", { desc = "窗口 减高" })
map("n", "<C-Left>", "<cmd>vertical resize -2<cr>", { desc = "窗口 减宽" })
map("n", "<C-Right>", "<cmd>vertical resize +2<cr>", { desc = "窗口 加宽" })

-- ---------- 旧配置保留：可视模式粘贴不覆盖寄存器 ----------
map("x", "<leader>p", [["_dP]], { desc = "粘贴不覆盖寄存器" })

-- ---------- 旧配置保留：翻页/跳转后居中 ----------
map("n", "<C-d>", "<C-d>zz")
map("n", "<C-u>", "<C-u>zz")
map("n", "n", "nzzzv")
map("n", "N", "Nzzzv")

-- ---------- 旧配置保留：LSP 重命名别名（LazyVim 用 <leader>cr） ----------
map("n", "<leader>rn", function()
  return vim.lsp.buf.rename()
end, { desc = "重命名符号" })

-- ---------- 旧配置保留：复制当前文件绝对路径 ----------
map("n", "<leader>yp", function()
  local p = vim.fn.expand("%:p")
  vim.fn.setreg("+", p)
  vim.notify("已复制路径：" .. p, vim.log.levels.INFO)
end, { desc = "复制绝对路径" })

-- ---------- 打开使用手册 ----------
-- 不熟 LazyVim 键位时按一下就能翻手册，省得去文件系统里找。
-- <leader>u 是 LazyVim 的 ui 分组，uH 在该分组里没被占用（已实测验证）。
-- 两个位置都试：个人 clone 时手册在仓库根；系统级安装时在 /usr/local/share/doc。
map("n", "<leader>uH", function()
  local config_dir = vim.fn.fnamemodify(
    vim.fn.resolve(debug.getinfo(1, "S").source:sub(2)),
    ":h:h:h"
  )
  local candidates = {
    config_dir .. "/USAGE.md",
    "/usr/local/share/doc/nvim-system/USAGE.md",
  }
  for _, doc in ipairs(candidates) do
    if vim.uv.fs_stat(doc) then
      vim.cmd.edit(vim.fn.fnameescape(doc))
      return
    end
  end
  vim.notify("找不到使用手册（试过：" .. table.concat(candidates, "、") .. "）", vim.log.levels.WARN)
end, { desc = "使用手册" })

-- ============================================================================
-- 用户自定义键位入口（可选）
--
-- 为什么需要这个：系统键位是在 VeryLazy 阶段由 LazyVim 统一注册的
-- （见 LazyVim/lua/lazyvim/config/init.lua 的 M.setup，它注册了
--  nvim_create_autocmd("User", { pattern = "VeryLazy", callback = ... M.load("keymaps") }))。
-- 实测发现用户自己改键有两条错误路径：
--   * 在 ~/.config/nvim/lua/plugins/*.lua 用 init 抢先 set → 被这里覆盖，无效；
--   * 自己建 ~/.config/nvim/lua/config/keymaps.lua → 因为用户目录在 rtp 更前面，
--     require("config.keymaps") 命中用户文件，系统这套键位整体不加载，
--     <leader>h / <leader>uH 等全部消失。
-- 所以系统在最后主动加载一个用户文件，让覆盖发生在「系统键位全部就位之后」。
--
-- 用法：用户建 ~/.config/nvim/lua/config/keymaps-local.lua，内容形如
--   vim.keymap.set("n", "<leader>ff", "<cmd>Telescope find_files<cr>", { desc = "我自己的找文件" })
-- 删除该文件即恢复全系统默认，无需管理员参与。
-- ============================================================================
do
  local user_keys = vim.fn.expand("~/.config/nvim/lua/config/keymaps-local.lua")
  if (vim.uv or vim.loop).fs_stat(user_keys) then
    local ok, err = pcall(dofile, user_keys)
    if not ok then
      vim.notify("用户键位文件加载失败：" .. tostring(err), vim.log.levels.WARN)
    end
  end
end

-- ============================================================================
-- 对照表（旧 → 新），保证「换配置后没有按键消失」：
--   <leader>ff/fg/fb/fr/fh  → LazyVim 同义键（<leader>ff 找文件、<leader>sg 全局搜、
--                              <leader>fb 缓冲区、<leader>fr 最近、<leader>sh 帮助）
--   <leader>e 文件树        → 完全一致
--   gd gD gI gr K / [d ]d   → LazyVim 已内置，同样的键
--   <leader>ca code action  → 完全一致
--   <leader>uH 使用手册      → 新增（打开 /usr/local/share/doc/nvim-system/USAGE.md）
--   <leader>q 退出 / <leader>x 保存退出
--                              → 用 LazyVim 的 <leader>qq（退出）/<leader>ww（保存窗口）
--                                或直接用 :w / :x。旧键 <leader>q/<leader>x 在 LazyVim 里
--                                是「退出/诊断」分组的入口，强行覆盖会连带废掉，
--                                所以这里不覆盖，需要的话自行加两行。
-- ============================================================================
