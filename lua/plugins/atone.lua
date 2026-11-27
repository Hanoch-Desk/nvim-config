-- ============================================================================
-- atone.nvim —— 撤销树（undotree）可视化
--   https://github.com/XXiaoA/atone.nvim   GPL-3.0   nvim 0.12 可用
--
-- 与 nvim 0.12 内置 :undotree 的区别：
--   内置版零配置、够用；atone 多了 TreeSitter 语法高亮 diff、词级内联高亮、
--   持久化书签（可模糊查找）、自动跟随 buffer 切换、compact 图样式。
--   LazyVim 没有内置 undotree 插件，所以这里是纯新增，不存在覆盖冲突。
--
-- 懒加载：:Atone 命令由 require("atone").setup() 注册，所以用 cmd 触发即可，
--         不进入启动路径（不影响 90ms 的冷启动）。
-- ============================================================================
return {
  {
    "XXiaoA/atone.nvim",
    cmd = "Atone",
    ---@module "atone"
    ---@type AtoneConfig
    opts = {
      ui = {
        border = "rounded", -- 与 which-key 的圆角保持一致
        compact = true, -- 竖向紧凑图，占宽度小，适合窄终端

        -- 【必须关掉】分支符号用的是 flog-symbols 码位 U+F5D0-U+F60D。
        -- 本机 JetBrainsMono Nerd Font 对这个区段 62 个码位**全部缺失**
        -- （已用 fc-query 逐码位验证），只有 kitty/wezterm/ghostty 自带渲染、
        -- 不依赖字体。WSL 走 Windows Terminal，不在这个名单里，
        -- 开着会显示成方框或空白。关掉后用经典框线 U+2500/2502/251C，字体已覆盖。
        branch_symbols = false,
      },

      marks = {
        -- 书签落盘到各用户自己的 stdpath("data")，不与别人共享
        persist = true,
        -- 本机没装 fzf-lua，只有 telescope；builtin 作为最后兜底
        finders = { "telescope", "builtin" },
      },

      -- diff 预览：保留 TreeSitter 高亮（treesitter parser 已系统级编译到
      -- /usr/local/share/nvim/site/parser，全用户共用）
      diff_cur_node = {
        enabled = true,
        treesitter = true,
        inline_diff = true,
      },
    },

    config = function(_, opts)
      -- 书签持久化用 io.open(path, "w") 直接写，不会自动建父目录。
      -- 从未启动过 nvim 的用户 ~/.local/share/nvim 可能不存在，
      -- 这里先补上，避免首次 :Atone 后 set mark 报
      -- "Failed to write marks to ..."。
      vim.fn.mkdir(vim.fn.stdpath("data"), "p")
      require("atone").setup(opts)
    end,

    -- <leader>u 是 LazyVim 原生的 "ui" 分组；uU 在核心与全部 extras 里均未占用
    -- （已全库 grep 确认为 0 命中），放在这里语义也贴切（一个 UI 面板）。
    keys = {
      { "<leader>uU", "<cmd>Atone toggle<cr>", desc = "撤销树 Undo Tree" },
    },
  },
}
