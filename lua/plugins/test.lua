-- ============================================================================
-- neotest：单测的「跑 / 看 / 重跑」
--
-- 适配器不在本文件里声明：LazyVim 的 lang.python / lang.go extras 已经用
-- optional spec 把 neotest-python / neotest-golang 登记进 neotest 的 opts.adapters，
-- 这里只负责把它们转换成 neotest.setup 认识的形式并启动。
--
-- 键位用 <leader>T：LazyVim 官方 test.core extra 用的是 <leader>t，而本机
-- <leader>t 已经给了 toggleterm（见 plugins/toggleterm.lua），所以不用 extra，
-- 自己挂 neotest，键位整体挪到 <leader>T，避免和终端组互相覆盖。
--
-- 依赖：python 侧需要 pytest；go 侧用 go test（由 neotest-golang 调用）。
-- ============================================================================
local function test_keys()
  local nt = function() return require("neotest") end
  return {
    { "<leader>T", "", desc = "+测试" },
    { "<leader>Tr", function() nt().run.run() end, desc = "跑光标所在的测试" },
    { "<leader>Tf", function() nt().run.run(vim.fn.expand("%")) end, desc = "跑本文件全部测试" },
    { "<leader>Ta", function() nt().run.run(vim.uv.cwd()) end, desc = "跑整个项目" },
    { "<leader>Tl", function() nt().run.run_last() end, desc = "重跑上一次" },
    { "<leader>Ts", function() nt().summary.toggle() end, desc = "测试树" },
    { "<leader>To", function() nt().output.open({ enter = true, auto_close = true }) end, desc = "用例输出" },
    { "<leader>Tw", function() nt().watch.toggle(vim.fn.expand("%")) end, desc = "监听本文件" },
    { "<leader>Tx", function() nt().run.stop() end, desc = "停止" },
  }
end

-- LazyVim 的 extras 用 ["neotest-python"] = {...} 这种字符串键登记适配器，
-- 而 neotest 只认适配器对象；这里按 test.core 的做法转换一遍。
local function resolve_adapters(adapters)
  local out = {}
  for name, conf in pairs(adapters or {}) do
    if type(name) == "number" then
      out[#out + 1] = type(conf) == "string" and require(conf) or conf
    elseif conf ~= false then
      local ok, mod = pcall(require, name)
      if ok then
        if type(conf) == "table" and not vim.tbl_isempty(conf) then
          local called, replaced = pcall(mod, conf)
          mod = called and replaced or mod
        end
        out[#out + 1] = mod
      end
    end
  end
  return out
end

return {
  {
    "nvim-neotest/neotest",
    dependencies = {
      "nvim-neotest/nvim-nio",
      "nvim-lua/plenary.nvim",
      "antoinemadec/FixCursorHold.nvim",
      "nvim-treesitter/nvim-treesitter",
    },
    keys = test_keys(),
    config = function(_, opts)
      opts = opts or {}
      opts.adapters = resolve_adapters(opts.adapters)
      opts.status = opts.status or { virtual_text = true } -- 行尾直接标 ✓ / ✗
      opts.output = opts.output or { open_on_run = false } -- 不抢焦点，挂了再 <leader>To
      require("neotest").setup(opts)
    end,
  },
}
