-- 系统级自动命令（所有用户共享）
local aug = vim.api.nvim_create_augroup("SystemShared", { clear = true })

-- 保存时自动创建不存在的父目录（沿用旧配置的便利行为）
vim.api.nvim_create_autocmd("BufWritePre", {
  group = aug,
  callback = function(ev)
    local dir = vim.fn.fnamemodify(ev.file, ":p:h")
    if vim.fn.isdirectory(dir) == 0 then
      vim.fn.mkdir(dir, "p")
    end
  end,
})

-- 从 Windows 侧（/mnt/c、/mnt/d）打开的文件：避免生成 swap/undo 拖慢
vim.api.nvim_create_autocmd("BufReadPost", {
  group = aug,
  callback = function(ev)
    local name = vim.api.nvim_buf_get_name(ev.buf)
    if name:match("^/mnt/[a-z]/") then
      vim.b[ev.buf].bigfile_hint = true
    end
  end,
})

-- 记住上次光标位置
vim.api.nvim_create_autocmd("BufReadPost", {
  group = aug,
  callback = function(ev)
    local mark = vim.api.nvim_buf_get_mark(ev.buf, '"')
    local lcount = vim.api.nvim_buf_line_count(ev.buf)
    if mark[1] > 0 and mark[1] <= lcount then
      pcall(vim.api.nvim_win_set_cursor, 0, mark)
    end
  end,
})
