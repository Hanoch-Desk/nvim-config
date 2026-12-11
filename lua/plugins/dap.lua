-- ============================================================================
-- 断点调试（nvim-dap）
--
-- 这里沿用本机“只用系统工具、不靠 mason 下载”的做法：
--   * mason-nvim-dap 关掉自动安装，只有手动 :DapInstall 才会下载适配器
--   * Python 走 `<解释器> -m debugpy.adapter`，优先当前 venv 的解释器
--   * Go 走 PATH 上的 dlv
-- 缺依赖时不会静默失败：第一次打开对应语言的文件时提醒一次，并给出安装命令。
-- 键位全部由 LazyVim 的 dap.core extra 提供（<leader>d*）。
-- ============================================================================
local function pick_python()
  local venv = vim.env.VIRTUAL_ENV
  if venv and vim.uv.fs_stat(venv .. "/bin/python") then
    return venv .. "/bin/python"
  end
  return vim.fn.exepath("python3") ~= "" and vim.fn.exepath("python3") or "python3"
end

local checked, warned = {}, {}
local function warn_once(key, msg)
  if warned[key] then return end
  warned[key] = true
  vim.notify(msg, vim.log.levels.WARN)
end

local function ensure_python()
  if checked.python then return end
  checked.python = true
  local py = pick_python()
  if vim.fn.system({ py, "-c", "import debugpy" }) ~= nil and vim.v.shell_error ~= 0 then
    warn_once("python", ("Python 调试缺少 debugpy：执行 `%s -m pip install debugpy`"):format(py))
  end
end

local function ensure_go()
  if checked.go then return end
  checked.go = true
  if vim.fn.exepath("dlv") == "" then
    warn_once("go", "Go 调试缺少 dlv：执行 `go install github.com/go-delve/delve/cmd/dlv@latest`")
  end
end

return {
  {
    "jay-babu/mason-nvim-dap.nvim",
    opts = {
      automatic_installation = false, -- 不自动下载 delve / python 适配器
      ensure_installed = {},
    },
  },
  {
    "mfussenegger/nvim-dap-python",
    dependencies = { "mfussenegger/nvim-dap" },
    config = function()
      local py = pick_python()
      require("dap-python").setup(py)
      vim.api.nvim_create_autocmd("FileType", { pattern = "python", callback = ensure_python })
    end,
  },
  {
    "leoluz/nvim-dap-go",
    dependencies = { "mfussenegger/nvim-dap" },
    config = function()
      require("dap-go").setup()
      vim.api.nvim_create_autocmd("FileType", { pattern = "go", callback = ensure_go })
    end,
  },
}
