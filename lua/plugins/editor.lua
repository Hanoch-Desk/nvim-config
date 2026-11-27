-- ============================================================================
-- Flash + which-key —— 两者都已经包含在 LazyVim 核心插件里，这里只是显式声明
-- 「确保启用」，并做一处真正需要的覆盖（which-key 圆角边框）。
--
-- 历史说明（为什么本文件很短）：
--   早先这里还写过 flash 的 modes.search.enabled = false 和插入模式的
--   <esc> 映射，核查后确认两者都是负收益，已删除：
--     * flash 的 search 模式默认就是关的（LazyVim plugins/editor.lua:31-35
--       给的是 opts = {}），写 false 等于没写。
--     * LazyVim config/keymaps.lua:52-57 已对 {"i","n","s"} 绑了 <esc>，
--       是 expr 映射，会执行 vim.cmd("noh") + LazyVim.cmp.actions.snippet_stop()
--       再返回 "<esc>"。自己再绑一条会覆盖掉清高亮和跳出 snippet 的能力。
-- ============================================================================
return {
  {
    "folke/flash.nvim",
    enabled = true,
    -- 不覆盖 opts：LazyVim 的 s / S / r / R / <c-s> 键位与默认配置即可用。
  },

  {
    "folke/which-key.nvim",
    enabled = true,
    opts = {
      -- LazyVim 已设 preset = "helix" 与整套分组说明，这里只加圆角边框。
      win = { border = "rounded" },
    },
  },
}
