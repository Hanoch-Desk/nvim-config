-- Treesitter：parser 编译到各用户自己的 stdpath("data")/site
--
-- 以前编译到 /usr/local/share/nvim/site（root 所有），普通用户不可写，
-- 结果是"要么管理员预先装好、要么每次打开文件报 E739"。现在跟随用户：
-- 第一次打开某种文件时按需编译，坏了自己 :TSUpdate 就能修。
return {
  {
    "nvim-treesitter/nvim-treesitter",
    opts = function(_, opts)
      opts.install_dir = vim.fn.stdpath("data") .. "/site"
      -- 按「shell / Python / Go + 日常」裁剪：去掉 html/javascript/jsdoc/
      -- tsx/typescript/xml 六个前端 parser（用不到，还占编译时间）；
      -- 补上 gomod / gosum，否则 go.mod 没有高亮。
      opts.ensure_installed = {
        "bash", "c", "diff", "go", "gomod", "gosum", "json",
        "lua", "luadoc", "luap", "markdown", "markdown_inline",
        "printf", "python", "query", "regex", "toml",
        "vim", "vimdoc", "yaml",
      }
    end,
  },
}
