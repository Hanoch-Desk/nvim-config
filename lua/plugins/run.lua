-- ============================================================================
-- 一键运行当前文件 —— 补上 IDE 的 Run 按钮
--
-- 为什么不用 `:!python3 %`：它是同步阻塞的，跑个 web server 会卡死编辑器，
-- 输出也埋在 messages 里翻不动。这里复用一个常驻终端 job（toggleterm），
-- 第二次按就是重跑，输出留在下方窗口。
--
-- 键位：<leader>Rr（<leader>R 是“运行”分组；<leader>t 已被 toggleterm 占用）
-- ============================================================================
local runners = {
  python = function(f)
    local py = vim.env.VIRTUAL_ENV and (vim.env.VIRTUAL_ENV .. "/bin/python") or "python3"
    return ("%s -u %s"):format(vim.fn.shellescape(py), f) -- -u 关缓冲，print 立刻出现
  end,
  lua        = function(f) return "lua " .. f end,
  go         = function(f) return "go run " .. f end,
  javascript = function(f) return "node " .. f end,
  typescript = function(f) return "npx --yes tsx " .. f end, -- 需要 tsx（首次会自动下载）
  sh         = function(f) return "bash " .. f end,
  bash       = function(f) return "bash " .. f end,
  zsh        = function(f) return "zsh " .. f end,
}

local term
local function get_term()
  if not term then
    term = require("toggleterm.terminal").Terminal:new({
      direction = "horizontal",
      size = 14,
      close_on_exit = false, -- 进程退出后保留输出，方便回看报错
      auto_scroll = true,
    })
  end
  return term
end

local function run_file()
  local file = vim.api.nvim_buf_get_name(0)
  if file == "" then
    vim.notify("buffer 还没有文件名，先 :w 存一次", vim.log.levels.WARN)
    return
  end
  if vim.bo.modified then vim.cmd("silent write") end -- 像 IDE 一样先存盘

  local build = runners[vim.bo.filetype]
  if not build then
    vim.notify("还没给 " .. vim.bo.filetype .. " 配运行命令", vim.log.levels.WARN)
    return
  end

  local t = get_term()
  t:open(14)
  -- \3 = Ctrl-C：先打断上一次还在跑的进程；true 让光标回到代码
  t:send({ "\3", "clear", build(vim.fn.shellescape(file)) }, true)
end

return {
  {
    "akinsho/toggleterm.nvim",
    keys = { { "<leader>Rr", run_file, desc = "运行当前文件" } },
  },
  {
    "folke/which-key.nvim",
    opts = { spec = { { "<leader>R", group = "运行" } } },
  },
}
