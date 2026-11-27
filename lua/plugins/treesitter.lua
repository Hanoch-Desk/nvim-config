-- Treesitter：parser 编译到系统共享目录，全用户复用
local SYSTEM_SITE = "/usr/local/share/nvim/site"
local writable = (vim.uv or vim.loop).fs_access(SYSTEM_SITE, "W") == true

return {
  {
    "nvim-treesitter/nvim-treesitter",
    opts = function(_, opts)
      -- 解析器统一放在 /usr/local/share/nvim/site/parser（root 编译一次，所有人共用）
      opts.install_dir = SYSTEM_SITE

      -- 普通用户没有写权限：不要尝试自动 TSInstall，否则每次开文件都报权限错误。
      -- 需要的语言由管理员用 sudo nvim 执行 :TSInstall <lang> 统一添加。
      if not writable then
        opts.ensure_installed = {}
      else
        opts.ensure_installed = {
          "bash", "c", "diff", "html", "javascript", "jsdoc", "json",
          "lua", "luadoc", "luap", "markdown", "markdown_inline",
          "printf", "python", "query", "regex", "toml", "tsx",
          "typescript", "vim", "vimdoc", "xml", "yaml",
        }
      end
    end,
  },
}
