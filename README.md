# 系统级 Neovim 配置（LazyVim + Flash + which-key）

**配置装一次、全用户共用（root 只读）；插件每人一份（在各自家目录，可写）。**

> 日常按键与工作流看 [USAGE.md](./USAGE.md)；nvim 里按 `<leader>uH` 直接打开。
> 本文件面向维护者：安装、布局、实现约束、排障。

## 一、安装 / 升级 / 卸载

```bash
sudo bash install.sh --check     # 先体检：架构、磁盘、网络、旧残留、个人配置冲突
sudo bash install.sh             # 正式安装（幂等，可反复执行）
```

- 日志：`/var/log/nvim-system-install.log`
- 链路慢先设镜像：`GITHUB_MIRROR=https://ghfast.top sudo -E bash install.sh`
  它同时作用于脚本下载和第 7 步预热时 lazy 的 clone；镜像通过 `GIT_CONFIG_*`
  环境变量只注入这一条命令，**不写 `~/.gitconfig`**（避免以后 `git push` 也走代理）。
- 脚本自带 nvim（v0.13.0）、tree-sitter CLI（0.27.2）与 Go（≥1.22）的下载，不再假设机器上已有；
  Go 之后会继续 `go install` gopls / dlv / gofumpt / goimports（走 `goproxy.cn`）；
  nvim < 0.11 会被换掉（配置用到 `vim.uv` 与 nvim-treesitter 主分支）。

脚本流程（内部编号 0/8–8/8）：体检 → 备份旧配置为 `nvim-classic` → 部署配置 → 装 LSP/格式化工具 →
装 `nvim-classic` 包装脚本 → 部署手册 → 收敛权限 → 以探针用户首启预热并冒烟 → 结果校验。
最后一步是硬门槛，任何一项不达标直接 `exit 1`。

卸载：

```bash
sudo rm -rf /etc/xdg/nvim /etc/xdg/nvim-classic /usr/local/share/doc/nvim-system \
            /opt/nvim-linux-x86_64 /opt/lua-language-server /opt/marksman /usr/local/go \
            /usr/local/bin/{nvim,nvim-classic,lua-language-server,marksman,ruff,stylua,tree-sitter,go,gofmt,gopls,dlv}
rm -rf ~/.local/share/nvim ~/.local/state/nvim     # 每用户，各自删
```

## 二、最终布局

| 路径 | 用途 | 权限 |
|---|---|---|
| `/etc/xdg/nvim` | LazyVim 系统配置（本仓库内容） | root:root 644/755，全局可读 |
| `/etc/xdg/nvim-classic` | 旧的手写配置（`nvim-classic` 打开） | root:root，全局可读 |
| `~/.local/share/nvim/lazy` | **每个用户自己的插件库** | 该用户所有，可写 |
| `~/.local/share/nvim/site` | 该用户的 treesitter parser | 该用户所有 |
| `~/.local/state/nvim/lazy-lock.json` | 只读配置时的锁文件副本 | 该用户所有 |
| `/opt/nvim-linux-x86_64` | Neovim v0.13.0 | root |
| `/opt/lua-language-server`、`/opt/marksman` | Lua / Markdown LSP | root |
| `/usr/local/go` | Go 工具链（官方 tarball，`GO_MIN=1.22`） | root |
| `/usr/local/bin/{nvim,nvim-classic,lua-language-server,marksman,ruff,stylua,tree-sitter,go,gofmt,gofumpt,goimports,gopls,dlv}` | 包装脚本与工具 | root 755 |
| `/usr/local/share/doc/nvim-system` | USAGE.md + 本文件 | root，全局可读 |
| `/usr/local/share/fonts/nerd-fonts` | JetBrainsMono Nerd Font | root，全局可读 |

命令：

- `nvim` → LazyVim（系统默认）
- `nvim-classic` → 旧的手写配置
- 手册：`less /usr/local/share/doc/nvim-system/USAGE.md` 或 nvim 里 `<leader>uH`

## 三、谁在用哪份配置（优先级，最容易搞错的一条）

Neovim 的配置查找顺序：`$XDG_CONFIG_HOME/nvim` → `~/.config/nvim` → `/etc/xdg/nvim`（取第一个存在的）。

所以：

| 用户目录状态 | 实际生效的配置 | 插件位置 |
|---|---|---|
| 没有 `~/.config/nvim` | `/etc/xdg/nvim`（本次安装的） | `~/.local/share/nvim/lazy` |
| 有 `~/.config/nvim` | 他自己那份，**系统配置完全不加载** | 由他自己那份决定 |

结论：**系统级配置只服务"没有个人配置"的用户**。装着个人 clone 的人（比如开发机的
owner）不受系统安装影响，也不该受影响。想让某用户改用系统配置，先移走他的
`~/.config/nvim`（可改名保留）。

个人化的三条路，按侵入程度排序：

| 想改什么 | 做法 | 影响范围 |
|---|---|---|
| 只改键位 | 建 `~/.config/nvim/lua/config/keymaps-local.lua` | 只影响自己，其余全走系统配置（见第四节） |
| 改配置细节 / 加插件 | `git clone` 本仓库到 `~/.config/nvim` | 只影响自己，完全接管 |
| 改所有人 | 改 `/etc/xdg/nvim` 后重跑 `install.sh` | 全机 |

## 四、用户自定义键位的钩子

`lua/config/keymaps.lua` 末尾会 `dofile` 用户的
`~/.config/nvim/lua/config/keymaps-local.lua`（如果存在），删除即恢复默认。

**为什么需要专门的钩子，而不是让用户自己写**：系统键位是在 LazyVim 的 `VeryLazy`
阶段统一注册的，实测两条直觉路径都有害：

| 用户做法 | 实测结果 |
|---|---|
| `lua/plugins/*.lua` 里用 `init` 抢先 `vim.keymap.set` | 改键**无效**，被覆盖 |
| 自建 `lua/config/keymaps.lua` | 同名模块顶掉系统文件，**整套键位消失** |

由系统在「所有默认键位就位之后」主动加载用户文件，覆盖才是安全的。

## 五、为什么不再用"全系统共享只读插件库"

上一版把插件装在 `/usr/local/share/nvim/lazy`（root 预装、普通用户只读）。
它在真实使用中暴露出结构性缺陷，一次故障就能让全机配置挂掉：

1. **装一半 = 全机不可用。** 共享库里只要 LazyVim 没装完（只剩 `lazy.nvim`），
   lazy 就报 `No specs found for module "lazyvim.plugins"`，所有用户的配置一起失去功能。
2. **只读 = 永不痊愈。** 普通用户没有写权限，无法 `:Lazy restore` 自救；
   只能等管理员发现并补装。
3. **root 的 PATH 与用户不同。** 用 `sudo bash install.sh` 时，sudo 的 `secure_path`
   看不到 `~/.local/bin/nvim`，预装步骤以 `env: 'nvim': No such file or directory`
   静默失败——正是第 1 条里那个"只剩 lazy.nvim"的现场。

改成每用户插件后，代价是每人首次启动要装一遍（约 5-15 分钟，取决于网络；脚本已替首个用户预热），
换来的是：**故障半径从"全机"缩到"一个人"，且用户自己能 `:Lazy restore` 修好**。

| 维度 | 共享只读库（旧） | 每用户插件（现） |
|---|---|---|
| 首次启动 | 立即（root 预装） | 5-15 分钟，或由 install.sh 预热 |
| 磁盘 | 一份（约 150MB） | 每用户一份 |
| `:Lazy update` | 必须 root | 用户自己就能升 |
| 装坏了的后果 | 全机配置挂掉 | 只影响本人，可自愈 |
| 插件隔离 | 无（升版本影响所有人） | 有 |

## 六、关键实现约束（都踩过，改配置前必读）

1. **`/etc/xdg` 不是 `stdpath("config")`。**
   lazy.nvim 的 `performance.rtp.reset` 默认为 true，会把 rtp 重置成
   `{ stdpath("config"), stdpath("data")/site, lazy, VIMRUNTIME, lib, ... }`。
   对没有个人配置的用户，`stdpath("config")` 是不存在的 `~/.config/nvim`，
   于是 `/etc/xdg/nvim` 被整个丢掉。
   → `lua/config/lazy.lua` 用 `debug.getinfo(1,"S").source` 反推 `CONFIG_DIR`，
   写 `performance.rtp = { reset = true, paths = { CONFIG_DIR, SITE } }`。

2. **`opts` 不能写成纯 table，必须写函数。**
   LazyVim 的 nvim-lspconfig spec 本身是 `opts = function() ... end`，
   写成 `opts = { servers = {...} }` 会把函数结果整个替换，LazyVim config 读
   `opts.diagnostics.virtual_text` 时 nil 报错，结果**所有 LSP 都不注册**。
   → 一律 `opts = function(_, opts) ... return opts end`。

3. **`opts_extend` 的字段用 table 永远清不空。**
   `mason.nvim` 声明了 `opts_extend = { "ensure_installed" }`，extras 会往里追加。
   `opts = { ensure_installed = {} }` 只是"合并空表"。
   → 必须 `opts = function(_, opts) opts.ensure_installed = {} ... end`。

4. **LazyVim 的 explorer/picker/cmp 三组默认值会互相吞掉 extras。**
   留 `"auto"` 时选中的 snacks 会把显式 import 的 `extras.editor.neo-tree`
   通过 `fix_imports` 判为 disabled 整体丢弃。
   → `options.lua` 显式锁 `lazyvim_picker="telescope"`、`lazyvim_cmp="nvim-cmp"`、
   `lazyvim_explorer="neo-tree"`。

5. **Python 默认用 pyright，不是 basedpyright。**
   `lazyvim/plugins/extras/lang/python.lua` 是 `vim.g.lazyvim_python_lsp or "pyright"`。
   → `options.lua` 设 `g.lazyvim_python_lsp = "basedpyright"`。

6. **LuaLS 三个坑**（见 `plugins/lsp.lua` 注释与 `install.sh` 文件头）：
   tarball 不能 `--strip-components=1`（顶层有 `bin/` 和根级 `main.lua`）；
   不能 symlink（它靠 argv[0] 定位运行时，必须包装脚本）；
   必须 `--logpath` 指到用户自己的 `stdpath("state")`，否则只读 `/opt` 下启动即崩。

7. **marksman 是 .NET 单文件程序**，缺 libicu 会崩。
   → 包装脚本里 `DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1`，免装 libicu。

8. **本网络 git 协议不可靠。**
   大仓库频繁 `fatal: early EOF` / `GnuTLS recv error (-110)`。
   → lazy 侧 `git.timeout = 600`、`git.filter = true`；脚本侧 `--depth 1`，失败回落 tarball。
   tarball 装法没有 `.git`，lazy 更新时会视为非 git 仓库——仅用于兜底。

9. **`snacks.nvim` 是 LazyVim 核心强依赖。**
   它目录为空时级联报错 `module 'snacks' not found` → LSP 全部不注册。
   `install.sh` 的冒烟测试会校验关键插件是否声明齐全。

10. **`telescope-fzf-native.nvim` 的 `make` 现在由用户自己跑。**
    插件目录可写，lazy 的 `build` 能正常执行；缺 `cc`/`make` 时会退回纯 Lua 排序
    （正确但慢），不再像共享库时代那样必然失败。

11. **`lazyvim.config.keymaps` 是在 `User VeryLazy` 回调里才加载的**。
    headless 下直接查键位会查不到——这是探测时机问题，不是配置错误。
    写断言前先 `nvim_exec_autocmds("User", { pattern = "VeryLazy" })`。

12. **不要覆盖 LazyVim 的 `<esc>`。**
    LazyVim 对 `{"i","n","s"}` 绑了 expr 映射，同时做「清高亮 + snippet_stop + 回 normal」，
    自己再绑一条是负收益。

13. **`nvim-classic` 的插件是它自己的一套。**
    `NVIM_APPNAME=nvim-classic` 使 `stdpath("data")` 变成 `~/.local/share/nvim-classic`，
    首次启动要装 21 个插件（慢但一次）。之后同样归用户自己所有。

14. **锁文件必须可写。**
    配置目录 root 只读时，`lazy.lua` 把 `lockfile` 换到
    `stdpath("state")/lazy-lock.json` 并在首次从配置目录复制一份。
    否则 `:Lazy update` 每次都会因为写不进去而报错。

15. **Go 的下载源要国内可达。**
    `go.dev` 在本机不通（curl 直接超时），`golang.google.cn` 的 JSON 能取版本但大包 302 到不通的域名。
    脚本按「golang.google.cn 的 JSON/阿里云目录列表/go.dev」取版本，按「阿里云 → go.dev → google.cn」
    下载；实测阿里云 70MB 包 5 秒内下完。`GOPROXY` 默认 `https://goproxy.cn,direct`。

16. **探针必须隔离 `XDG_CONFIG_HOME`。**
    `install.sh` 用空目录做 `XDG_CONFIG_HOME` 再配 `XDG_CONFIG_DIRS=/etc/xdg`，
    否则探针用户若恰好有 `~/.config/nvim`，测的是他那一份，系统配置坏了也能"通过"。

## 七、验证方式

```bash
# 插件是否齐全（个人配置 / 系统配置都适用）
nvim --headless -c 'lua local p=require("lazy.core.config").plugins
  local n=0 for _ in pairs(p) do n=n+1 end
  io.stdout:write("declared="..n.."\n") io.stdout:flush()' -c 'qa!'
# 干净克隆期望 51（仓库里若另有个人 spec 会更多）；只有十几个说明没装齐，:Lazy restore

# 模拟"没有个人配置的用户"，验证系统级配置本身能起（不写任何文件）
XDG_CONFIG_HOME=$(mktemp -d) XDG_CONFIG_DIRS=/etc/xdg \
  nvim --headless -c 'qa!' 2>&1 | grep -E 'E[0-9]+:|No specs' || echo OK

# fzf 扩展是否可用
nvim --headless -c 'lua
  local ok, e = pcall(function() require("telescope").load_extension("fzf") end)
  io.stdout:write("fzf ok=" .. tostring(ok) .. " err=" .. tostring(e) .. "\n")' -c 'qa!'
```

探针技巧：headless 下 `print()` 常被吞，用 `io.stdout:write(...)` + `flush`。
判断插件"存在"要查 `require("lazy.core.config").plugins[spec]`，
**不能**查 `package.loaded`（懒加载时为空）。

## 八、LSP 覆盖

| 文件类型 | LSP | 二进制 |
|---|---|---|
| lua | lua_ls | `/usr/local/bin/lua-language-server` → `/opt/lua-language-server` |
| go | gopls | `/usr/local/bin/gopls` |
| python | basedpyright + ruff | npm 全局 `basedpyright`、`/usr/local/bin/ruff` |
| bash | bashls | npm 全局 `bash-language-server` |
| json | jsonls | npm 全局 `vscode-json-language-server` |
| yaml | yamlls | npm 全局 `yaml-language-server` |
| markdown | marksman | `/usr/local/bin/marksman` → `/opt/marksman` |

全部 `mason = false`，直连系统二进制，全用户共用一份，不各自下载。

## 九、Nerd Font

图标（devicons / lualine / neo-tree / telescope）需要 Nerd Font，否则显示成方框。

- 位置：`/usr/local/share/fonts/nerd-fonts/`，JetBrainsMono Nerd Font 两族共 8 个 ttf。
- 来源：优先复制 Windows 已装的同名 ttf（零下载、与终端一致），没有才从 GitHub 下载。
- 验证：`fc-list : family | grep -i nerd` 期望 2 个 family。

**覆盖边界**：JetBrainsMono Nerd Font 缺 flog-symbols 分支符号区段
`U+F5D0-U+F60D`（62 个码位），所以 `atone.nvim` 关掉了 `ui.branch_symbols`，
退回经典框线 `U+2500/2502/251C`。

## 十、atone.nvim（撤销树）

`XXiaoA/atone.nvim`，现代 undotree，懒加载（`cmd = "Atone"`），不进启动路径。

- 入口：`<leader>uU` 或 `:Atone`。
- 书签持久化：`marks.persist = true`，落在各用户的 `stdpath("data")/atone_marks.json`；
  atone 直接 `io.open(...,"w")` 不建父目录，所以 `config` 里先 `mkdir`。
- mark picker：`{ "telescope", "builtin" }`，两者都没有也不会报错。

## 十一、升级插件（不需要 root）

```bash
nvim            # 任意用户，升自己的那份
:Lazy update
:TSUpdate       # 更新 treesitter parser（装在 ~/.local/share/nvim/site）
:qa
```

系统配置和锁文件是 root 所有，普通用户改不了；**但插件与 parser 完全归用户**，
所以升级、补装、修复都不需要管理员。管理员升级配置：

```bash
cd nvim-config && git pull && sudo bash install.sh
```

## 十一之二、慢网络下装插件

```bash
GITHUB_MIRROR=https://ghfast.top nvim
```

本次会话内 nvim 触发的所有 git（`:Lazy install` / `:Lazy update`、lazygit）都会把
`github.com` 改写成镜像，退出即失效，不落任何配置文件。不设就是直连。

## 十二、仓库结构（仓库根 = 配置根）

本仓库根目录本身就是一份可直接使用的配置，`git clone` 到 `~/.config/nvim`
或部署到 `/etc/xdg/nvim` 都不需要挪文件。

```
init.lua              入口
lazy-lock.json        版本锁（条目数随依赖增减，以文件为准）
lua/config/*.lua      autocmds / keymaps / lazy / options
lua/plugins/*.lua     自定义 spec（editor / lsp / treesitter / atone / mason / toggleterm / legacy）
install.sh            系统级安装脚本
nvim-preflight.sh     独立只读体检（不进仓库也可单独用）
README.md             本文件（维护者向）
USAGE.md              使用手册（使用者向）
```

`install.sh` 部署配置的核心语句：

```bash
cp -a "$SRC_DIR/init.lua" "$SRC_DIR/lua" "$SYS_CONF/"
[[ -f "$SRC_DIR/lazy-lock.json" ]] && cp -a "$SRC_DIR/lazy-lock.json" "$SYS_CONF/"
```

**不要上传** `~/.local/share/nvim/lazy`（约 150MB）和 `.../site/parser`
（按机器架构编译的 .so）：前者由锁文件还原，后者要在目标机现编。

## 十二之二、精简取舍（2026-12）

目标：shell / Python / Go + 日常使用，去掉用不上的。

| 去掉的 | 原因 | 代价 |
|---|---|---|
| `extras.lang.docker`（dockerls + hadolint） | 不写 Dockerfile | 以后要写 Dockerfile，把 extra 加回并装 hadolint |
| html / javascript / jsdoc / tsx / typescript / xml parser | 前端语言用不到 | 打开这些文件没有 treesitter 高亮，仍可正常编辑 |
| golangci-lint | 与 gopls 的 `staticcheck` 重叠，约 60MB | Go 的 lint 只剩 gopls |
| catppuccin | LazyVim 自带的第二主题，从不加载 | 无，tokyonight 不受影响 |

补上的：Go 工具链 + gopls + dlv、`gomod`/`gosum` parser、shellcheck 接进 nvim-lint。
插件数：干净克隆 51 个（本机另有 4 个未提交 spec 时 55 个）。

## 十三、排障

| 现象 | 原因 / 处理 |
|---|---|
| `No specs found for module "lazyvim.plugins"` | 插件库残缺（多半是装到一半）。`:Lazy restore`；仍不行就 `rm -rf ~/.local/share/nvim/lazy` 重开 |
| `E739: Cannot create directory .../site` | parser 被指到只读目录。本仓库的 `treesitter.lua` 已改为 `stdpath("data")/site`，出现此错说明用的是旧配置 |
| 打开文件满屏 `plugin not installed` | 首次启动还在装；等它装完，或 `:Lazy restore` |
| `:Lazy update` 报写权限错误 | 配置目录只读是正常的；锁文件应已回退到 `stdpath("state")`。若仍报错，检查 `~/.local/state/nvim` 是否可写 |
| 装了系统配置但我的 nvim 没变 | 你有 `~/.config/nvim`，它优先。移走或改用 `keymaps-local.lua` |
| 图标是方框 | 终端字体不是 Nerd Font |
| Go 文件没有补全 / 调试报缺少 dlv | 重跑 `sudo bash install.sh`（会自动装 Go + gopls + dlv），或手动 `go install` |
| 某个 LSP 没启动 | `<leader>cl` 看当前文件的服务器，或 `:checkhealth lsp` |
| 系统配置加载报错 | `sudo bash install.sh --check`，再看 `/var/log/nvim-system-install.log` |
