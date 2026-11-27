# 系统级 Neovim 配置（LazyVim + Flash + which-key）

全系统共享、所有用户开箱即用。普通用户只读，管理员统一升级。

> **日常怎么用（按键、工作流）看 [USAGE.md](./USAGE.md)**。<br>
> 本文件讲的是安装、布局、实现约束和排障，面向维护者。<br>
> 用户也可以直接在 nvim 里按 `<leader>uH` 打开使用手册。

## 一、安装 / 升级

```bash
sudo bash nvim-system/install.sh
```

脚本幂等，可反复执行。日志：`/var/log/nvim-system-install.log`

## 二、最终布局

| 路径 | 用途 | 权限 |
|---|---|---|
| `/etc/xdg/nvim` | LazyVim 系统默认配置 | root:root 644 |
| `/etc/xdg/nvim-classic` | 旧的手写配置（`nvim-classic` 打开） | root:root 644 |
| `/etc/xdg/nvim/lazy-lock.json` | 统一锁版本（42 个含 `.git` 的插件） | root:root 644 |
| `/usr/local/share/nvim/lazy` | 全用户共享插件库（48 项） | root:root，a+rX |
| `/usr/local/share/nvim/site` | treesitter parser/queries（30 个 .so） | root:root，a+rX |
| `/usr/local/share/doc/nvim-system` | 使用手册 + 本文件（用户可读） | root:root，a+rX |
| `/usr/local/share/fonts/nerd-fonts` | JetBrainsMono Nerd Font（8 个 ttf） | root:root，a+rX |
| `/usr/local/bin/nvim-classic` | 旧配置启动包装脚本 | root:root 755 |
| `/usr/local/bin/lua-language-server` | Lua LSP 包装脚本 → `/opt/lua-language-server` | root:root 755 |
| `/opt/lua-language-server` | Lua LSP 3.19.2 | root:root |
| `/opt/marksman` | Markdown LSP | root:root |
| `/usr/local/bin/marksman` | marksman 包装脚本（设 ICU invariant） | root:root 755 |

命令：

- `nvim` → LazyVim（系统默认）
- `nvim-classic` → 旧的手写配置
- 使用手册：`less /usr/local/share/doc/nvim-system/USAGE.md` 或 nvim 里 `<leader>uH`
- 用户改键：`~/.config/nvim/lua/config/keymaps-local.lua`（详见 USAGE.md 第十一之二节）

## 二之二、用户自定义键位的钩子

`lua/config/keymaps.lua` 末尾会主动加载用户的
`~/.config/nvim/lua/config/keymaps-local.lua`（如果存在），删除即恢复默认。

**为什么需要专门做一个钩子，而不是让用户自己写**：系统键位是在 LazyVim 的
`VeryLazy` 阶段统一注册的。实测发现两条直觉路径都有害：

| 用户做法 | 实测结果 |
|---|---|
| `~/.config/nvim/lua/plugins/*.lua` 用 `init` 抢先 `vim.keymap.set` | 改键**无效**，被覆盖 |
| 自建 `~/.config/nvim/lua/config/keymaps.lua` | 同名模块顶掉系统文件，**`<leader>h`、`<leader>uH` 等整套键位消失** |
| 用 `config` 提供 `VeryLazy` autocmd | 改键生效，但**替换掉 LazyVim 自己的 config**，同样整套键位消失 |

所以由系统在「所有默认键位就位之后」主动 `dofile` 用户文件，覆盖才是安全的。

## 三、为什么是这套方案

- **不装 kickstart.nvim**：kickstart 的是"从零开始的教学模板"，且 master 分支已全面改用 `vim.pack.add`。
- **不用 vim.pack**（nvim 0.12 内置）：`runtime/lua/vim/pack.lua:228` 的 `get_plug_dir()` 返回
  `vim.fn.stdpath('data')..'/site/pack/core/opt'`，受 stdpath 约束，**无法写到全系统共享目录**，
  因此这里用 lazy.nvim 并把 `root` 指到 `/usr/local/share/nvim/lazy`。
- **Flash 和 which-key 不用单独装**：LazyVim 核心已内置 `flash.nvim` 与 `which-key.nvim`
  （`lua/lazyvim/plugins/editor.lua`）。旧配置里也没有这两个，属于本次新增。

## 四、关键实现约束（踩过的坑，改配置前必读）

1. **`/etc/xdg` 不是 `stdpath("config")`。**
   lazy.nvim 的 `performance.rtp.reset` 默认为 true，会把 rtp 重置成
   `{ stdpath("config"), stdpath("data")/site, lazy, VIMRUNTIME, lib, stdpath("config")/after }`。
   对没有个人配置的用户，`stdpath("config")` 是不存在的 `~/.config/nvim`，
   于是 `/etc/xdg/nvim` 被整个丢弃。
   → `lua/config/lazy.lua` 用 `debug.getinfo(1,"S").source` 反推 `CONFIG_DIR`，
   写 `performance.rtp = { reset = true, paths = { CONFIG_DIR, SYSTEM_SITE } }`。

2. **`opts` 不能写成纯 table，必须写函数。**
   LazyVim 的 nvim-lspconfig spec 本身是 `opts = function() ... end`，
   产出 `diagnostics / inlay_hints / codelens / folds / format / servers["*"]`。
   写成 `opts = { servers = {...} }` 会把函数结果整个替换掉，
   LazyVim config 函数读 `opts.diagnostics.virtual_text` 时 nil 报错，
   结果**所有 LSP 都不注册**。
   → 一律 `opts = function(_, opts) ... return opts end`。

3. **`opts_extend` 的字段用 table 永远清不空。**
   `mason.nvim` 声明了 `opts_extend = { "ensure_installed" }`，
   而 LazyVim extras 会往里追加 `goimports/gofumpt/golangci-lint/hadolint/delve`。
   `opts = { ensure_installed = {} }` 只是"合并空表"，什么都没清掉。
   → 必须 `opts = function(_, opts) opts.ensure_installed = {} ... end`。

4. **LazyVim 的 explorer/picker/cmp 三组默认值会互相吞掉 extras。**
   留 `"auto"` 时选中的 snacks 会把显式 import 的
   `lazyvim.plugins.extras.editor.neo-tree` 通过 `fix_imports` 判为 disabled 整体丢弃。
   → `options.lua` 显式锁 `lazyvim_picker="telescope"`、`lazyvim_cmp="nvim-cmp"`、
   `lazyvim_explorer="neo-tree"`。

5. **Python 默认用 pyright，不是 basedpyright。**
   `lazyvim/plugins/extras/lang/python.lua:9` 是 `vim.g.lazyvim_python_lsp or "pyright"`。
   → `options.lua` 设 `g.lazyvim_python_lsp = "basedpyright"`，
   否则会去起一个本机根本不存在的 `pyright` 进程。

6. **LuaLS 三个坑**（`plugins/lsp.lua` 里都有注释）：
   - tarball 顶层同时有 `bin/lua-language-server` 和根级 `main.lua`，
     **不能 `--strip-components=1`**，否则 `cannot open /opt/main.lua`。
   - **不能 symlink**：它靠 argv[0] 定位运行时文件，symlink 会解析到 `/usr/local/bin`。
   - **必须 `--logpath`**：默认把日志/缓存写进安装目录，
     `/opt` 只读时普通用户启动即崩
     （`create_directories: "/opt/lua-language-server/log/cache/<pid>": Permission denied`）。

7. **marksman 是 .NET 单文件程序**，缺 libicu 会崩。
   → 包装脚本里 `export DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1`，免装 libicu。

8. **本网络 git 协议不可靠。**
   大仓库（snacks.nvim 18MB、LazyVim 16899 objects）频繁
   `fatal: early EOF` / `GnuTLS recv error (-110)` / `Connection timed out`。
   → 一律 `--depth 1 --single-branch`，失败回落 codeload tarball。
   **注意**：tarball 装法没有 `.git`，lazy 更新时会视为非 git 仓库。

9. **`snacks.nvim` 是 LazyVim 核心强依赖。**
   它目录为空时级联报错
   `module 'snacks' not found` → `lsp/keymaps.lua:62: attempt to index global 'Snacks'`
   → gitsigns 配置失败 → **LSP 全部不注册**。
   install.sh 里有专门的体检步骤。

10. **`telescope-fzf-native.nvim` 必须在共享库里预编译。**
    LazyVim `plugins/extras/editor/telescope.lua:67-70` 是
    `build = (build_cmd ~= "cmake") and "make" or ...` + `enabled = build_cmd ~= nil`。
    没有 `build/libfzf.so` 时整条 dependency 被禁用 → telescope 退回纯 Lua 排序
    （正确但慢），且每次加载都会尝试 `lazy.build()`，普通用户对共享库没写权限必然失败。
    → `install.sh` 里有 `make -C .../telescope-fzf-native.nvim` 步骤（幂等）。

11. **`lazyvim.config.keymaps` 是在 `User VeryLazy` 回调里才加载的**
    （`LazyVim/lua/lazyvim/config/init.lua:190-196`）。
    headless 下用 `-c 'luafile ...'` 探测键位时 `vim_did_enter=0`、VeryLazy 尚未触发，
    此时 `<esc>` / `j` / `<C-h>` 全部查不到 —— **是探测时机问题，不是配置错误**。
    写断言前先 `vim.api.nvim_exec_autocmds("User", { pattern = "VeryLazy" })`。

12. **不要覆盖 LazyVim 的 `<esc>`。**
    `LazyVim/lua/lazyvim/config/keymaps.lua:52-57` 对 `{"i","n","s"}` 绑了 expr 映射，
    同时做「清高亮 + `LazyVim.cmp.actions.snippet_stop()` + 回 normal」。
    自己再绑一条（哪怕内容是 `"<esc>"`）都会覆盖掉 snippet_stop，是负收益。

13. **`nvim-classic` 必须复用共享库。**
    旧配置 `lazypath = stdpath("data").."/lazy/lazy.nvim"`，
    `NVIM_APPNAME=nvim-classic` 会把它变成 `~/.local/share/nvim-classic`，
    每个用户首启动都要 clone 21 个插件（实测挂起 3 分钟以上）。
    → 已改为 `SHARED_ROOT` + `install.missing = 仅 root 为 true`。
    **注意**：lazy.nvim 没有 `install_missing` 这个选项，正确写法是 `install = { missing = ... }`。

## 五、验证方式

```bash
# 任意用户，任意目录
nvim --headless -c 'lua local p=require("lazy.core.config").plugins
  local n=0 for _ in pairs(p) do n=n+1 end
  io.stdout:write("declared="..n.."\n") io.stdout:flush()' -c 'qa!'
# 期望 declared=43

# 键位断言必须先触发 VeryLazy（否则 LazyVim 的 keymaps 还没加载）
nvim --headless -c 'lua
  vim.api.nvim_exec_autocmds("User", { pattern = "VeryLazy", modeline = false })
  local b = vim.api.nvim_replace_termcodes("<esc>", true, true, true)
  for _, m in ipairs({"i","n","s"}) do
    local d = vim.fn.maparg(b, m, false, true)
    io.stdout:write(m .. " expr=" .. tostring(d.expr) .. " cb=" .. tostring(d.callback ~= nil) .. "\n")
  end
  io.stdout:flush()' -c 'qa!'
# 期望三行都是 expr=1 cb=true（说明 LazyVim 原版 <esc> 未被覆盖）

# fzf 扩展是否可用
nvim --headless -c 'lua
  local ok, e = pcall(function() require("telescope").load_extension("fzf") end)
  io.stdout:write("fzf ok=" .. tostring(ok) .. " err=" .. tostring(e) .. "\n") io.stdout:flush()' -c 'qa!'
# 期望 fzf ok=true err=nil
```

探针技巧：headless 下 `print()` 常被吞，用 `io.stdout:write(...)` + `io.stdout:flush()`。
判断插件是否"存在"要查 `require("lazy.core.config").plugins[spec]`，
**不能**查 `package.loaded`（lazy 懒加载，未触发时为空）。

## 六、LSP 覆盖

| 文件类型 | LSP | 二进制 |
|---|---|---|
| lua | lua_ls | `/usr/local/bin/lua-language-server` → `/opt/lua-language-server` |
| go | gopls | `/usr/local/bin/gopls` |
| python | basedpyright + ruff | `/usr/bin/basedpyright`、`/usr/local/bin/ruff` |
| bash | bashls | `/usr/bin/bash-language-server` |
| json | jsonls | `/usr/bin/vscode-json-language-server` |
| yaml | yamlls | `/usr/bin/yaml-language-server` |
| dockerfile | dockerls | `/usr/bin/docker-langserver` |
| markdown | marksman | `/usr/local/bin/marksman` → `/opt/marksman` |

全部 `mason = false`，直连系统二进制，18 个用户共享一份，不各自下载。

## 七、Nerd Font

Neovim 的图标（devicons / lualine / neo-tree / telescope / mini.icons）需要 Nerd Font，
否则会显示成方框。

- **WSL 内**：`/usr/local/share/fonts/nerd-fonts/`，JetBrainsMono Nerd Font + Mono 两族共 8 个 ttf，
  覆盖 12225 个码位（Powerline U+E0B0、devicons U+E6xx/U+Fxxx、Plane 16 U+F0xxx 全部命中）。
- **来源**：优先直接复制 Windows 已装的同名 ttf（零下载、与终端版本完全一致）；
  Windows 侧没有时才从 `ryanoasis/nerd-fonts` release 下载。
- **Windows Terminal**：`profiles.defaults.font.face` 已设为 `JetBrainsMono Nerd Font Mono`，
  终端显示本来就正常；WSL 内那份是为了让 `fc-list` / `fc-match` 能解析、
  GUI 版 nvim 和 WSLg 图形程序不出现方框。

验证：

```bash
fc-list : family | grep -i nerd          # 期望 2 个 family
fc-match "JetBrainsMono Nerd Font Mono"  # 期望解析到 JetBrainsMonoNerdFontMono-Regular.ttf
```

**字体覆盖有边界**：JetBrainsMono Nerd Font 对 **flog-symbols 分支符号区段
`U+F5D0-U+F60D`（62 个码位）完全缺失**（已用 `fc-query -f %{charset}` 逐码位验证）。
任何用这套码位画 git 分支图的插件，在本机都必须关掉该特性、退回经典框线
（`U+2500/2502/251C`，字体已覆盖）。已按此处理的：`atone.nvim` 的
`ui.branch_symbols = false`。

## 八、atone.nvim（撤销树）

`XXiaoA/atone.nvim` —— 现代 undotree，懒加载，不进入启动路径。

- **入口**：`<leader>uU` 或 `:Atone`（`:Atone open|toggle|close|focus`）。
- **为什么用 `cmd = "Atone"` 懒加载**：`:Atone` 命令在 `M.setup()` 内注册
  （`lua/atone/init.lua:87`），所以 `cmd` 触发即可，冷启动仍是 ~90ms。
- **必须关 `branch_symbols`**：原因见第七节的字体覆盖边界。
- **书签持久化**：`marks.persist = true`，落在各用户自己的
  `stdpath("data")/atone_marks.json`。atone 用 `io.open(path,"w")` 直接写、
  **不会建父目录**（`lua/atone/mark.lua:181-193`），所以 `config` 里先
  `vim.fn.mkdir(vim.fn.stdpath("data"), "p")`。
- **mark picker finders**：`{ "telescope", "builtin" }`——本机没有 fzf-lua；
  builtin 永远可用，所以就算 telescope 也没了不会报错。

## 九、升级插件（需要 root）

```bash
sudo -i nvim
:Lazy update
:TSUpdate
:qa
```

普通用户只读，`:Lazy update` 会失败——这是设计意图。

## 十、插件库位置自适应（同一份配置，两种机器都能跑）

`lua/config/lazy.lua` 不再把 `/usr/local/share/nvim/lazy` 写死，而是启动时判断
插件库该放哪。判断顺序如下，第一个成立的就采用：

| 顺序 | 条件 | 结果 | `vim.g.lazy_plugin_mode` |
|---|---|---|---|
| 1 | 候选目录里**已有** `lazy.nvim` | 直接复用，只读也没关系 | `shared` |
| 2 | 候选目录**可读且可写**（空库，管理员首次装） | 就地装进去 | `shared-fresh` |
| 3 | 其余（目录不存在 / 只读且空 / 无权限） | 回退 `stdpath("data")/lazy`，lazy 自己装 | `personal` |

候选目录默认是 `/usr/local/share/nvim/lazy`，可用环境变量覆盖：

```bash
NVIM_PLUGIN_ROOT=$HOME/.local/share/nvim/lazy nvim   # 强制走个人目录
```

**为什么第 1 条要单独列**：第 2 条只看"可写"是不够的。本机共享库是
`root:root` 只读，如果只判"可写"就会把**已经装好的 45 个插件全判为不可用**，
于是每个普通用户都要把 45 个插件重新 clone 一遍——这正好是全系统共享要避免的事。
先看"有没有装好"就不会误判。

**锁文件跟着配置走**：`LOCKFILE = CONFIG_DIR .. "/lazy-lock.json"`。
这样 A、B 两种形态都是「配置仓库自带版本锁」，换机器版本一致。

**实测（2026-11-27）**

| 场景 | mode | 结果 |
|---|---|---|
| 本机共享库（只读，已装好） | `shared` | root 与 ubuntu 都是 `plugins=45`、`colors=tokyonight-night`，全部落在共享库 |
| 候选路径不存在（模拟 clone 到新机器） | `personal` | 回退 `~/.local/share/nvim/lazy`；不误建那个不存在的目录；冷启动 **336 秒**装完 45 个插件，配色正常 |
| 候选目录存在、可写、但空 | `shared-fresh` | lazy.nvim 就地装进该目录 |

**版本锁被遵守**：模拟新机器 clone 后抽查 `LazyVim` 的实际 commit，与 `lazy-lock.json` 里记录的一致。

**启动耗时（`--startuptime`，5 次）**

| 形态 | 耗时 |
|---|---|
| 系统配置（root，共享库可写） | 20~22 ms（首次 47 ms，磁盘缓存未热） |
| 系统配置（ubuntu，共享库只读） | 20~23 ms |
| `nvim-classic`（旧手写配置，21 插件） | 46~47 ms（首次 125 ms） |

**注意 `NVIM_NO_AUTOINSTALL=1` 会关掉自动安装**，只适合安装脚本预克隆时用。
普通用户不需要设置它。

## 十一、仓库结构（仓库根 = 配置根）

本仓库根目录本身就是一份可直接使用的 Neovim 配置，这样别人 `git clone` 到
`~/.config/nvim` 之后不需要挪任何文件：

```
init.lua            入口
lazy-lock.json      47 个插件的版本锁
lua/config/*.lua    autocmds / keymaps / lazy / options
lua/plugins/*.lua   8 个自定义 spec
install.sh          系统级安装脚本（可选）
README.md           本文件（维护者向）
USAGE.md            使用手册（使用者向）
UPLOAD-TO-GITHUB.md 上传到 GitHub 的步骤
```

`install.sh` 里对应的部署语句是：

```bash
cp -a "$SRC_DIR/init.lua" "$SRC_DIR/lua" "$SYS_CONF/"
[[ -f "$SRC_DIR/lazy-lock.json" ]] && cp -a "$SRC_DIR/lazy-lock.json" "$SYS_CONF/"
```

**不要上传** `/usr/local/share/nvim/lazy`（约 100 MB 插件）和
`/usr/local/share/nvim/site/parser`（按机器架构编译的 .so）—— 前者由
`lazy-lock.json` 还原，后者要目标机自己编。
