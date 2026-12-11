-- ============================================================================
-- 精简覆盖层：只写「对 LazyVim 默认做减法/换实现」的几处，集中放便于回滚
--
-- 1) catppuccin：LazyVim 自带的第二套主题，本机只用 tokyonight night，
--    禁掉后不再下载/更新（省 3MB，且 :Lazy 列表更干净）。
-- 2) nvim-lint：默认只有 fish，lang.go/lang.docker 会往里加带 golangcilint /
--    hadolint。本机不装这两个二进制（go 的检查交给 gopls 的 staticcheck），
--    所以把表整个换成 shellcheck，只服务 shell 脚本。
-- ============================================================================
return {
  { "catppuccin/nvim", enabled = false },

  {
    "mfussenegger/nvim-lint",
    opts = function(_, opts)
      opts.linters_by_ft = {
        sh = { "shellcheck" },
        bash = { "shellcheck" },
      }
      return opts
    end,
  },
}
