-- ============================================================================
-- 旧配置细节保留 —— 主题 / 状态栏 / 诊断样式 / Go 保存格式化
-- ============================================================================
local map = vim.keymap.set

return {
  -- 旧配置：tokyonight style = "night"
  -- LazyVim 默认就是 tokyonight，但默认 style 是 "storm"，这里改回 night
  {
    "folke/tokyonight.nvim",
    opts = { style = "night" },
  },

  -- 旧配置：lualine theme = "tokyonight"，全局状态栏
  {
    "nvim-lualine/lualine.nvim",
    opts = {
      options = {
        theme = "tokyonight",
        globalstatus = true,
        -- 旧配置没开 section separators，LazyVim 默认开了，关掉更接近旧观感
        section_separators = { left = "", right = "" },
        component_separators = { left = "|", right = "|" },
      },
    },
  },

  -- 旧配置：诊断浮动窗圆角 + 显示来源
  {
    "neovim/nvim-lspconfig",
    opts = {
      diagnostics = {
        virtual_text = { spacing = 2, prefix = "●" },
        severity_sort = true,
        float = { border = "rounded", source = true },
        signs = true,
      },
    },
  },

  -- 旧配置：Go 文件保存时走 LSP 格式化（gopls 顺手整理 import）
  -- LazyVim 默认是 conform 格式化，这里给 Go 显式接上 gopls，保持旧行为
  {
    "stevearc/conform.nvim",
    optional = true,
    opts = {
      formatters_by_ft = {
        -- 用 gopls 而不是 gofmt/goimports，import 分组行为跟旧配置一致
        go = { "gofumpt", "goimports", "gofmt" },
      },
      formatters = {
        gofumpt = { command = "gofumpt", args = { "-w", "$FILENAME" }, stdin = false },
        goimports = { command = "goimports", args = { "-w", "$FILENAME" }, stdin = false },
      },
    },
  },

  -- 旧配置：<leader>e 打开文件树（LazyVim 的 neo-tree extra 用 <leader>e 也是文件树，
  -- 但那是「聚焦当前文件」；这里额外保留一个纯 toggle，行为与旧配置一致）
  {
    "nvim-neo-tree/neo-tree.nvim",
    optional = true,
    keys = {
      { "<leader>E", "<cmd>Neotree toggle<cr>", desc = "文件树 toggle" },
    },
    opts = {
      close_if_last_window = true, -- 旧配置设置
    },
  },

  -- 旧配置：<leader>ff/fg/fb/fr/fh 这组 telescope 键
  -- LazyVim 的 telescope extra 已经提供 <leader>ff / <leader>sg / <leader>fb / <leader>fr / <leader>sh
  -- 为了让肌肉记忆直接可用，这里把旧键补成别名（不覆盖，只新增指向同一功能）
  {
    "nvim-telescope/telescope.nvim",
    optional = true,
    init = function()
      local tb = function(name)
        return function()
          require("lazy").load({ plugins = { "telescope.nvim" } })
          require("telescope.builtin")[name]()
        end
      end
      map("n", "<leader>ff", tb("find_files"), { desc = "查找文件" })
      map("n", "<leader>fg", tb("live_grep"), { desc = "全局搜索" })
      map("n", "<leader>fb", tb("buffers"), { desc = "缓冲区" })
      map("n", "<leader>fr", tb("oldfiles"), { desc = "最近文件" })
      map("n", "<leader>fh", tb("help_tags"), { desc = "帮助" })
    end,
  },
}
