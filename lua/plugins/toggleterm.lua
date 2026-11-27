-- ============================================================================
-- toggleterm.nvim —— 可切换的终端
--
-- 为什么还要装它：LazyVim 自带的 `Snacks.terminal`（<leader>ft / <C-/>）只能
-- 开一个浮动终端，没有「多个命名终端 + 在它们之间切换」的概念，
-- 也没有横向/纵向/浮动的分向控制。toggleterm 补的正是这些。
--
-- 两者不冲突：<leader>ft 仍是 snacks 的，<leader>t* 归 toggleterm。
--
-- 键位选择说明（实测确认这些键原先都空闲）：
--   <leader>tt / th / tv / tf / t1..t3 —— 全部 taken=false
--   <leader>t 前缀在 which-key 里原本没有分组，这里注册一个。
-- ============================================================================
return {
  {
    "akinsho/toggleterm.nvim",
    -- 进终端模式不需要按任何键去加载，但真正用之前不必加载
    cmd = { "ToggleTerm", "TermExec" },
    keys = {
      { "<leader>tt", "<cmd>ToggleTerm<cr>", desc = "终端（当前目录）" },
      { "<leader>th", "<cmd>ToggleTerm direction=horizontal<cr>", desc = "终端（下方）" },
      { "<leader>tv", "<cmd>ToggleTerm direction=vertical size=60<cr>", desc = "终端（右侧）" },
      { "<leader>tf", "<cmd>ToggleTerm direction=float<cr>", desc = "终端（浮动）" },
      { "<leader>t1", "<cmd>1ToggleTerm<cr>", desc = "终端 1" },
      { "<leader>t2", "<cmd>2ToggleTerm<cr>", desc = "终端 2" },
      { "<leader>t3", "<cmd>3ToggleTerm<cr>", desc = "终端 3" },
    },
    opts = {
      -- 不设全局 open_mapping：默认它是 <C-\>，会和终端里的
      -- 「<C-\><C-n> 退出终端模式」手感冲突。全部改用上面的 <leader>t*。
      open_mapping = false,

      -- 默认打开方式：下方横向，占 20 行，高度够看编译输出
      direction = "horizontal",
      size = function(term)
        if term.direction == "horizontal" then
          return 20
        elseif term.direction == "vertical" then
          return math.floor(vim.o.columns * 0.45)
        end
      end,

      -- 终端打开时不改编号、不抢焦点以外的行为
      start_in_insert = true,
      insert_mappings = true, -- 终端里也能用 <leader> 键切换
      terminal_mappings = true,
      persist_size = true,
      close_on_exit = true,

      -- 浮窗外观（与系统里 which-key / LSP 悬浮窗的 rounded 保持一致）
      float_opts = {
        border = "rounded",
        width = function() return math.floor(vim.o.columns * 0.8) end,
        height = function() return math.floor(vim.o.lines * 0.75) end,
      },

      -- 用 Nerd Font 的终端图标（已装 JetBrainsMono Nerd Font）
      highlights = {
        Normal = { link = "Normal" },
        NormalNC = { link = "NormalNC" },
      },

      shade_terminals = false, -- 不压暗背景，配色和普通窗口一致
      shading_factor = 2,
      shell = vim.o.shell,
      auto_scroll = true,
    },
    config = function(_, opts)
      require("toggleterm").setup(opts)

      -- ------------------------------------------------------------------
      -- 终端模式的退出便利：<esc> 回到 normal。
      -- LazyVim 只在 i/n/s 模式绑了 <esc>，t 模式没有，导致很多人
      -- 进终端后不知道按什么出来（正确答案是 <C-\><C-n>，但太难记）。
      -- ------------------------------------------------------------------
      vim.keymap.set("t", "<esc>", [[<C-\><C-n>]], { desc = "退出终端输入模式" })

      -- 在终端里用 <C-h/j/k/l> 切窗口（和普通模式一致）
      for _, k in ipairs({ "h", "j", "k", "l" }) do
        vim.keymap.set("t", "<C-" .. k .. ">", [[<C-\><C-n><C-w>]] .. k, { desc = "切窗口" })
      end

      -- 终端里也能用 <leader>w 保存当前文件（先退出终端模式）
      vim.keymap.set("t", "<leader>w", [[<C-\><C-n><cmd>w<cr>]], { desc = "保存" })
    end,
  },

  -- which-key 分组名，让按 <leader>t 之后弹出的菜单标题是中文可读的
  {
    "folke/which-key.nvim",
    opts = {
      spec = {
        { "<leader>t", group = "终端", icon = { icon = " ", color = "green" } },
      },
    },
  },
}
