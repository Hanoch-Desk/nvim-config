-- Mason：仅供查看 / 手动管理，不做任何自动安装
--
-- 本机 LSP 与工具链都是系统级（/usr/local/bin、/opt），不依赖 mason 下载。
-- 这样 18 个用户就不必各自下载几百 MB 的服务器副本。
--
-- 为什么用 opts = function 而不是 opts = {ensure_installed = {}}：
--   LazyVim 的 extras（lang.go、lang.docker 等）会给 mason 追加
--   ensure_installed = { "goimports", "gofumpt" } / { "golangci-lint" } / { "hadolint" }，
--   而 mason.nvim 的 spec 声明了 opts_extend = { "ensure_installed" }，
--   table 形式只会被「合并追加」，永远清不空。必须在合并完成后用函数手动清空。
return {
  {
    "mason-org/mason.nvim",
    opts = function(_, opts)
      opts.ensure_installed = {} -- 清空所有 extras 追加的自动安装项
      opts.PATH = "skip" -- 不把 mason 的 bin 塞进 PATH，避免遮蔽系统里的同名工具
      return opts
    end,
  },
  {
    "mason-org/mason-lspconfig.nvim",
    opts = function(_, opts)
      opts.ensure_installed = {} -- 同理：不要自动装任何 LSP 服务器
      opts.automatic_installation = false
      return opts
    end,
  },
}