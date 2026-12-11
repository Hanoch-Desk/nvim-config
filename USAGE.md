# Neovim 使用手册（LazyVim 系统配置）

> 这份文件是给**日常使用**的。想知道「按什么键」「什么场景用哪个功能」看这里。
> 安装、升级、实现细节、踩坑记录看 [README.md](./README.md)。
>
> 一个关键快捷键：**任何时刻按 `<leader>`（空格）然后停手**，
> which-key 会弹出当前可用的完整按键表。记不住就按空格等它。

---

## 零、第一次打开

```bash
nvim            # LazyVim（系统默认配置）
nvim 文件名      # 直接打开文件
nvim-classic    # 旧的手写配置（想对比或回退时用）
```

打开后是 LazyVim 的启动页。此时：

| 想做的事 | 按什么 |
|---|---|
| 打开一个文件 | `<leader>ff` 然后输入文件名 |
| 最近打开过的 | `<leader>fr` |
| 打开文件树 | `<leader>e` |
| 恢复上次的编辑现场 | `<leader>qs` |
| **打开本手册** | `<leader>uH` |

> `leader` 键 = **空格**。下文的 `<leader>ff` 就是「空格 f f」。

---

## 零之二、这套配置是谁的、我能不能改

| 情况 | 生效的配置 | 插件 |
|---|---|---|
| 你没有 `~/.config/nvim` | `/etc/xdg/nvim`（管理员统一装） | `~/.local/share/nvim/lazy`（你自己的） |
| 你有 `~/.config/nvim` | 你自己那份，系统配置不再加载 | 由你自己那份决定 |

**插件永远归你自己**：可以 `:Lazy update`、`:Lazy restore`、`:TSUpdate`，不需要 sudo。
**配置归管理员**：`/etc/xdg/nvim` 是 root 只读，改它要 sudo。

只想改键位不必接管整份配置，见第十一之二节；想连配置一起改，就 clone 一份到
`~/.config/nvim`——这时系统配置对你失效，是预期行为。

---

## 一、必须记住的 5 个键

先只记这五个，其余用到了再查。

| 键 | 作用 | 为什么重要 |
|---|---|---|
| `<leader>ff` | 找文件 | 比 `:e` 快得多，模糊匹配 |
| `<leader>sg` | 全局搜索内容 | 搜代码里的字符串，rg 驱动 |
| `<leader>e` | 文件树开关 | 看目录结构 |
| `s` | Flash 跳转 | 屏幕上任意位置，两三个键跳过去 |
| `<leader>w` | 保存 | 这是个**旧配置保留**的键，见下方说明 |

**关于 `<leader>w`**：LazyVim 原本把 `<leader>w` 当"窗口"分组。本系统按旧配置改成了
「保存」。窗口相关功能还在，只是分组提示不显示了：
`<leader>wd` 关闭窗口、`<leader>wm` 放大窗口。

---

## 二、找东西（Telescope）

LazyVim 默认的查找器，本系统锁定为 telescope。

### 常用

| 键 | 作用 |
|---|---|
| `<leader>ff` | 找文件（从项目根目录） |
| `<leader>fF` | 找文件（从当前工作目录） |
| `<leader>fr` | 最近打开的文件 |
| `<leader>fb` | 已打开的缓冲区列表 |
| `<leader>sg` | 全局搜索内容（项目根目录） |
| `<leader>sG` | 全局搜索内容（当前目录） |
| `<leader>sw` | 搜索光标下的单词（根目录） |
| `<leader>sh` | 搜索帮助文档 |
| `<leader>sk` | 搜索所有键位绑定 |
| `<leader>sc` | 命令历史 |
| `<leader>s/` | 搜索历史 |
| `<leader>sr` | 搜索并替换（跨文件） |

> `<leader>/` 不是"文件内模糊搜索"，它是 **live grep（项目根目录）**，
> 边打字边出结果，比 `<leader>sg` 更快看到实时过滤。文件内搜索用 `/` 或 `?`。

### 面板里怎么操作

打开 Telescope 后：

| 键 | 作用 |
|---|---|
| 直接打字 | 模糊过滤 |
| `<C-n>` / `<C-p>` | 下一个 / 上一个结果 |
| `<CR>` | 打开（当前窗口） |
| `<C-x>` | 水平分屏打开 |
| `<C-v>` | 垂直分屏打开 |
| `<C-t>` | 新标签页打开 |
| `<Tab>` | 多选（选中并往下移） |
| `<S-Tab>` | 多选（选中并往上移） |
| `<C-u>` / `<C-d>` | 预览窗向上 / 向下滚 |
| `<C-q>` | 全部结果送进 quickfix 列表 |
| `<C-/>` | 显示面板内所有键位 |
| `<Esc>` | 关闭 |

> 记住 `<C-/>`——在任何 Telescope 面板里按它，都会弹出该面板的键位帮助。

### 其他查找

| 键 | 作用 |
|---|---|
| `<leader>/` | 实时全局搜索（live grep，根目录） |
| `<leader>sD` | 当前文件的诊断列表 |
| `<leader>sd` | 全项目诊断列表 |
| `<leader>st` | 搜索 TODO / FIXME |
| `<leader>s"` | 寄存器列表 |
| `<leader>sm` | 跳转到标记 |
| `<leader>sj` | 跳转列表（jumplist） |
| `<leader>sq` | quickfix 列表 |

---

## 三、Flash —— 屏幕内快速跳转

这是本系统新增的能力（旧配置没有）。核心思路：**看到目标，按两个键就到了**，
不用数 `w`/`f`，也不用眼睛找行号。

| 键 | 模式 | 作用 |
|---|---|---|
| `s` | normal / visual / operator | 跳转（最常用） |
| `S` | normal / visual / operator | 按语法树跳转（跳到函数/块） |
| `r` | operator-pending | 远程操作（配合 `d`/`c`/`y`） |
| `R` | visual / operator | 在搜索结果内跳转 |

### 典型用法

**跳转**：按 `s`，然后输入目标附近的 1-2 个字符，屏幕上所有匹配处会标上字母，
按那个字母就跳过去。

```
s  →  输入 "usr"  →  所有 usr 处出现 a b c d  →  按 c  →  光标到第 3 个 usr
```

**配合操作符**（这是最好用的部分）：

| 想做的事 | 按键序列 |
|---|---|
| 删除到某个位置 | `d` `s` 输入字符 按标签 |
| 修改到某个位置 | `c` `s` 输入字符 按标签 |
| 复制到某个位置 | `y` `s` 输入字符 按标签 |

**按语法树跳**：`S` 会按 treesitter 语法节点标注（函数、if 块、参数列表等），
比字符匹配更符合意图。在长函数里跳转特别好用。

> 提示：`s` 只在 normal/visual/operator 模式生效，**不会劫持插入模式**，
> 所以在插入模式里正常输入 s 不受影响。

---

## 四、文件树（neo-tree）

`<leader>e` 打开/关闭（这是**旧配置保留**的键，与旧配置完全一致）。

### 树里怎么操作

| 键 | 作用 |
|---|---|
| `<CR>` | 打开文件 / 展开目录 |
| `l` | 打开（LazyVim 额外绑定，与回车等效） |
| `h` | 折叠当前节点 |
| `s` | 垂直分屏打开 |
| `S` | 水平分屏打开 |
| `t` | 新标签页打开 |
| `P` | 预览（浮窗） |
| `a` | 新建文件（名字末尾加 `/` 则建成目录） |
| `A` | 新建目录 |
| `d` | 删除 |
| `T` | 移到回收站 |
| `r` | 重命名 |
| `y` | 复制到剪贴板（剪贴板寄存器） |
| `x` | 剪切到剪贴板 |
| `p` | 粘贴 |
| `c` | 复制（另存为，会提示输入目标路径） |
| `m` | 移动（提示输入目标路径） |
| `Y` | 复制该节点的绝对路径（LazyVim 绑定） |
| `O` | 用系统默认程序打开（LazyVim 绑定） |
| `C` | 折叠整个节点树 |
| `z` | 全部折叠 |
| `R` | 刷新 |
| `H` | 显示/隐藏隐藏文件 |
| `o` | 排序方式切换（**不是打开文件**） |
| `<` / `>` | 上一个 / 下一个数据源（filesystem/buffers/git） |
| `q` | 关闭树窗口 |
| `?` | 显示树内所有键位 |

> **注意 `o` 不是"打开"**。neo-tree 里 `o` 是 `show_help`，用来切排序方式。
> 打开文件用 `<CR>` 或 `l`。这个反直觉的点很多人踩过。
>
> 树窗口关闭时会**自动退出**（`close_if_last_window = true`，旧配置行为），
> 不会留下一个空窗口。

---

## 五、写代码

### 补全（nvim-cmp）

输入时自动弹出候选。**注意：不会自动选中第一项**，避免误按回车选错。

| 键 | 作用 |
|---|---|
| `<C-n>` | 下一个候选 |
| `<C-p>` | 上一个候选 |
| `<C-b>` / `<C-f>` | 文档窗口向上 / 向下滚 |
| `<C-Space>` | 手动触发补全 |
| `<CR>` | 确认选中的项（没选中时就是普通回车） |
| `<C-y>` | 确认当前选中项 |
| `<C-e>` | 取消补全（abort） |
| `<Tab>` | 跳转到下一个 snippet 占位符 |
| `<S-Tab>` | 跳回上一个占位符 |

> `<C-e>` / `<C-n>` / `<C-p>` 这些是 **nvim-cmp 自己的映射**，只在补全菜单
> 可见时生效，不是 vim 的全局映射。所以 `:map` 里查不到它们，但按了确实有效。
> 配置来源：nvim-cmp 的 `mapping.preset.insert`（`<C-e>` = abort）
> 加上 LazyVim 在 `extras/coding/nvim-cmp.lua:42-59` 的覆盖。

> `<CR>` 的行为：如果**主动用 `<C-n>` 选中了某一项**，回车会确认它；
> 如果只是弹出了菜单但没选，回车就是换行。这个设计避免"想换行却补了个词"。

### LSP（代码智能）

| 键 | 作用 |
|---|---|
| `gd` | 跳到定义 |
| `gD` | 跳到声明 |
| `gr` | 查找所有引用 |
| `gI` | 跳到实现 |
| `gy` | 跳到类型定义 |
| `K` | 悬停文档 |
| `gK` | 签名帮助 |
| `<C-k>` | 签名帮助（插入模式也行） |
| `[d` / `]d` | 上一个 / 下一个诊断 |
| `[e` / `]e` | 上一个 / 下一个错误 |
| `<leader>ca` | 代码操作（code action，导入、重构等） |
| `<leader>cr` | 重命名符号（LazyVim 原版键） |
| `<leader>rn` | 重命名符号（**旧配置保留**的别名） |
| `<leader>cf` | 格式化当前文件 |
| `<leader>cd` | 当前行诊断 |
| `<leader>cs` | 文档符号列表 |
| `<leader>cS` | 引用/定义总览（Trouble 面板） |
| `<leader>cl` | LSP 服务器信息 |

> 这些 LSP 键**只在 LSP 成功附加到当前缓冲区后才存在**。打开一个没有
> LSP 的文件（比如纯文本）时它们不会响应——这是正常的设计，不是故障。
> 想确认当前文件挂上了哪个服务器：`<leader>cl` 或 `:checkhealth lsp`。
>
> **注意**：nvim 0.12 已移除 `:LspInfo` / `:LspRestart` 等旧命令，
> 网上老教程里的这些命令会报 `E492: Not an editor command`。

> 两个重命名键都可用：`<leader>cr` 是 LazyVim 的，`<leader>rn` 是旧配置留下的。

### 本系统支持的 LSP

| 文件类型 | 服务器 |
|---|---|
| lua | lua_ls |
| go | gopls |
| python | basedpyright + ruff |
| bash / sh | bashls |
| json | jsonls |
| yaml | yamlls |
| markdown | marksman |

全部由系统级安装，全用户共用一份，**不需要各人再下载**。

### 格式化

保存时**不会**自动格式化（除非手动开）。想开：

- `<leader>uf` 全局开关
- `<leader>uF` 仅当前缓冲区

手动格式化：`<leader>cf`

Go 文件格式化会依次尝试 `gofumpt` → `goimports` → `gofmt`（旧配置行为）。

---

## 六、撤销树（atone.nvim，本系统新增）

普通 `u` 只能线性撤销，一旦撤销后做了新改动，之前的分支就找不回来了。
撤销树把**所有历史状态**画成树，可以跳到任意分支。

| 键 / 命令 | 作用 |
|---|---|
| `<leader>uU` | 打开/关闭撤销树 |
| `:Atone` | 同上 |
| `:Atone help` | 完整按键表 |

### 树里怎么操作

| 键 | 作用 |
|---|---|
| `j` / `k` | 上下移动节点（支持 `3j` 这种计数） |
| `<CR>` | **跳转到该节点的状态**（核心操作） |
| `G` / `gg` | 跳到末尾 / 开头节点 |
| `u` / `<C-r>` | 对**被编辑的文件**撤销 / 重做一步 |
| `gd` | 浮动窗口显示该节点的 diff |
| `m` | 给节点设书签（`m` 后可跟 `0-9` 槽位或名字） |
| `x` / `X` | 删除书签 |
| `dM` | 删除所有书签 |
| `'` / `` ` `` | 跳到书签 |
| `s` | 书签模糊查找（用 telescope） |
| `=` | 设为"粘性 diff 基准" |
| `q` / `<C-c>` | 关闭 |
| `?` / `g?` | 树内帮助 |

> `u` / `<C-r>` 操作的是**原来那个文件**（atone 称之为 attached buffer），
> 不是树窗口本身。所以在树窗口里按 `u` 会撤销你的代码改动，树会自动刷新。

### 典型场景

**"我刚才瞎改了一通，想回到半小时前的样子"**

`<leader>uU` → 看树上的时间标签 → `j`/`k` 移到目标节点 → `gd` 预览 diff →
确认无误 → `<CR>` 跳过去。

**"分支太多了，标记一下重要状态"**

移到关键节点 → `m` `1` → 以后按 `` ` `` `1` 直接回来。

> 书签会持久化到 `~/.local/share/nvim/atone_marks.json`，重启 nvim 还在。

---

## 七、Git

| 键 | 作用 |
|---|---|
| `<leader>gg` | 打开 Lazygit（项目根目录） |
| `<leader>gG` | 打开 Lazygit（当前目录） |
| `<leader>gs` | git status（Telescope） |
| `<leader>gc` | 提交列表 |
| `<leader>gl` | 提交列表（与 gc 相同） |
| `<leader>gf` | 当前文件的历史 |
| `<leader>gb` | 当前行的 blame |
| `<leader>gB` | 在浏览器打开 |
| `<leader>gY` | 复制远程地址 |
| `<leader>gS` | stash 列表 |
| `<leader>ge` | Git Explorer |

> **没有 `<leader>gd`**。这个键在 LazyVim 里只有 snacks/fzf 版 picker 才绑定，
> 本系统锁定 telescope，所以不存在。看某文件的 diff 用 `<leader>gf`，
> 或直接在 Lazygit（`<leader>gg`）里看。

行内会显示 git 状态符号（新增/修改/删除）。

> `<leader>uG`（git 符号开关）只在**当前文件已被 git 跟踪**时才出现，
> 因为 gitsigns 是延迟加载的。打开一个非 git 仓库的文件时这个键不存在，
> 这是正常的。

---

## 八、窗口与缓冲区

### 窗口

| 键 | 作用 |
|---|---|
| `<C-h/j/k/l>` | 切到左/下/上/右窗口 |
| `<C-Up/Down>` | 增大 / 减小窗口高度（**旧配置保留**） |
| `<C-Left/Right>` | 减小 / 增大窗口宽度（**旧配置保留**） |
| `<leader>-` | 水平分屏（下方） |
| `<leader>\|` | 垂直分屏（右侧） |
| `<leader>wd` | 关闭当前窗口 |
| `<leader>wm` | 放大当前窗口（zen 模式） |

### 缓冲区（打开的文件）

| 键 | 作用 |
|---|---|
| `<leader>bb` | 切到另一个缓冲区 |
| `<leader>,` | 缓冲区选择器 |
| `<leader>bd` | 关闭当前缓冲区 |
| `<leader>bo` | 关闭其他所有缓冲区 |
| `<leader>bl` / `<leader>br` | 关闭左侧 / 右侧所有 |
| `<leader>bp` | 钉住缓冲区（防止被批量关闭） |
| `<S-h>` / `<S-l>` | 上一个 / 下一个缓冲区 |
| `<leader>fb` | 缓冲区列表（Telescope） |

### 标签页

| 键 | 作用 |
|---|---|
| `<leader><Tab><Tab>` | 新标签页 |
| `<leader><Tab>]` / `[` | 下一个 / 上一个 |
| `<leader><Tab>d` | 关闭标签页 |

---

## 九、搜索与替换

| 键 | 作用 |
|---|---|
| `/` | 向下搜索 |
| `?` | 向上搜索 |
| `n` / `N` | 下一个 / 上一个匹配（**跳转后自动居中**，旧配置行为） |
| `*` | 搜索光标下的词 |
| `<leader>h` | **清除搜索高亮**（旧配置保留） |
| `<Esc>` | 也清除高亮（LazyVim 原版行为） |
| `<leader>sr` | 跨文件搜索并替换 |
| `<leader>sw` | 搜索光标下的单词 |

> 注意：本系统**不常驻高亮**（`hlsearch = false`），搜完不会一直亮着。
> 这是旧配置的行为，跟 LazyVim 默认相反。

---

## 十、UI 开关（`<leader>u` 分组）

这些是 LazyVim 的界面开关，随时可以调：

| 键 | 作用 |
|---|---|
| `<leader>uw` | 自动换行开关 |
| `<leader>ul` | 行号开关 |
| `<leader>uL` | 相对行号开关 |
| `<leader>ud` | 诊断显示开关 |
| `<leader>us` | 拼写检查开关 |
| `<leader>ug` | 缩进参考线开关 |
| `<leader>uT` | treesitter 高亮开关 |
| `<leader>uG` | git 符号开关 |
| `<leader>uz` | zen 模式（专注写作） |
| `<leader>uZ` | 放大当前窗口 |
| `<leader>ub` | 明暗背景切换 |
| `<leader>uC` | 配色方案预览切换 |
| `<leader>ur` | 重绘 + 清高亮 + 更新 diff |
| `<leader>un` | 清除所有通知 |

---

## 十一、本系统特有的键位

这些是**旧配置保留下来的**，LazyVim 原本没有或含义不同：

| 键 | 作用 | 说明 |
|---|---|---|
| `<leader>w` | **保存** | LazyVim 原本是"窗口"分组 |
| `<leader>Q` | 强制退出全部 | |
| `<leader>h` | 清除搜索高亮 | |
| `<C-d>` / `<C-u>` | 翻页并**居中** | |
| `n` / `N` | 跳转并**居中** | |
| `<C-Up/Down/Left/Right>` | 调整窗口大小 | |
| `<leader>rn` | 重命名符号 | 与 LazyVim 的 `<leader>cr` 并存 |
| `<leader>yp` | 复制文件绝对路径 | |
| `x` 模式下 `<leader>p` | 粘贴且不覆盖寄存器 | 仅在 visual / select 模式生效 |

> 最后一条需要强调：`<leader>p` **只在可视模式下**可用。normal 模式下
> `<leader>p` 没有绑定。用法：先 `v`/`V` 选中要替换的内容，再 `<leader>p` 粘贴，
> 你原来复制的内容还在寄存器里，可以继续粘。

**有意未保留的**：`<leader>q`（退出）和 `<leader>x`（保存退出）。因为 LazyVim
用这两个做分组入口（quit/session 和 diagnostics），强行覆盖会连带废掉整组功能。
替代方案：退出用 `:q` / `<leader>qq`，保存退出用 `:x` 或 `<leader>w` 后 `:q`。

---

## 十一之二、我想改键，去哪个文件改？

分两种情况，**先看你是想只改自己、还是改所有人**。

### 情况 A：只改我自己的（推荐，不需要管理员）

新建一个文件：

```
~/.config/nvim/lua/config/keymaps-local.lua
```

目录不存在就先建：

```bash
mkdir -p ~/.config/nvim/lua/config
$EDITOR ~/.config/nvim/lua/config/keymaps-local.lua
```

文件内容就是普通的 `vim.keymap.set`，例如：

```lua
-- 把我自己的 <leader>w 改成别的动作
vim.keymap.set("n", "<leader>w", "<cmd>write<cr>", { desc = "我自己的保存" })

-- 加一个系统里没有的键
vim.keymap.set("n", "<leader>fd", "<cmd>Telescope diagnostics<cr>", { desc = "我的诊断" })

-- 取消某个不想要的键（映射到 <Nop>）
vim.keymap.set("n", "<leader>yp", "<Nop>", { desc = "禁用复制路径" })
```

保存后重开 nvim 即可生效。**删掉这个文件就恢复全系统默认**。

> 这个文件是系统在「所有默认键位都装好之后」才加载的，所以能安全覆盖任何默认键，
> 而且**不会**影响其他键。这一点很重要，见下面的坑。

### ⚠️ 两个常见的错误做法（实测会出问题）

很多人第一反应是改下面两个位置，**但在这套系统上都会出问题**：

| 错误做法 | 后果 |
|---|---|
| 在 `~/.config/nvim/lua/plugins/*.lua` 里用 `init = function()` 抢着 `vim.keymap.set` | **你的改键无效**，被系统键位覆盖 |
| 自己在 `~/.config/nvim/lua/config/keymaps.lua` 建文件 | **系统那整套键位全部不加载**，`<leader>h`、`<leader>uH` 等都会消失 |

原因：系统键位是在 LazyVim 的 `VeryLazy` 阶段统一注册的
（`LazyVim/lua/lazyvim/config/init.lua` 的 `M.setup` 里注册了
`nvim_create_autocmd("User", { pattern = "VeryLazy", callback = ... M.load("keymaps") })`）。
抢先注册会被覆盖；而 `config/keymaps.lua` 因为是同名模块，用户目录在 rtp 里更靠前，
会整个顶掉系统那份文件。

**所以请用 `keymaps-local.lua`**，不要动上面两个位置。

### 情况 B：改所有人的（需要 root）

系统键位在：

```
/etc/xdg/nvim/lua/config/keymaps.lua
```

改完生效：

```bash
sudo $EDITOR /etc/xdg/nvim/lua/config/keymaps.lua
```

这个文件是 root 所有、普通用户只读，**改它必须用 sudo**。

如果是改**插件配置**（不是键位）而不是改键位，位置在：

```
/etc/xdg/nvim/lua/plugins/*.lua
```

| 文件 | 管什么 |
|---|---|
| `lua/plugins/editor.lua` | flash、which-key |
| `lua/plugins/lsp.lua` | LSP 服务器与它们的键 |
| `lua/plugins/extras.lua` | 启用了哪些 LazyVim extras |
| `lua/plugins/legacy.lua` | 旧配置风格的保留项（tokyonight night、lualine、telescope 键） |
| `lua/plugins/atone.lua` | 撤销树 |
| `lua/plugins/treesitter.lua` | treesitter |
| `lua/plugins/mason.lua` | mason（已关闭自动安装） |

### 改完之后要做什么

| 改的是 | 要不要跑 install.sh |
|---|---|
| `~/.config/nvim/lua/config/keymaps-local.lua` | **不用**，重开 nvim 即可 |
| `/etc/xdg/nvim/lua/config/keymaps.lua` | 不用，但要确认权限还是 root:root、其他人可读 |
| 往 `/etc/xdg/nvim/lua/plugins/` 加了新插件 | **不用**。各用户下次启动会自动装进他自己的库（首次会慢几十秒） |

修改系统文件后建议顺手校验一下，避免别人读不了：

```bash
sudo chown root:root /etc/xdg/nvim/lua/config/keymaps.lua
sudo chmod 644 /etc/xdg/nvim/lua/config/keymaps.lua
```

### 怎么确认改成功了

```bash
# 看某个键现在绑的是什么
nvim --headless -c 'lua
  vim.api.nvim_exec_autocmds("User", { pattern = "VeryLazy", modeline = false })
  local d = vim.fn.maparg("<leader>w", "n", false, true)
  io.stdout:write("desc=" .. tostring(d.desc) .. "\n") io.stdout:flush()' -c 'qa!'
```

`<leader>` 在 headless 里不会自动展开，更可靠的办法是直接在 nvim 里按
`<leader>` + 停顿，看 which-key 弹窗；或者 `<leader>sk` 搜索键位。

---

## 十二、其他实用

| 键 | 作用 |
|---|---|
| `<leader>l` | 打开 Lazy（插件管理器） |
| `<leader>cm` | 打开 Mason（LSP 安装器，本系统已全系统预装，一般用不到） |
| `<leader>n` | 通知历史 |
| `<leader>qq` | 退出全部 |
| `<leader>qs` | 恢复会话 |
| `<leader>ql` | 恢复上次会话 |
| `<leader>qd` | 不保存当前会话 |
| `<leader>.` | 打开临时缓冲区（随手记） |
| `<leader>S` | 选择临时缓冲区 |
| `<leader>?` | 当前缓冲区的键位（which-key） |
| `<leader>K` | 查光标下单词的文档（keywordprg） |
| `<leader>L` | 查看 LazyVim 更新日志 |

---

## 十三、终端与剪贴板

### 终端

这套系统里有**两个**终端方案，各管一件事，不冲突：

| 方案 | 键 | 特点 |
|---|---|---|
| snacks（LazyVim 自带） | `<leader>ft` / `<C-/>` | 开一个浮动终端，用完关掉 |
| toggleterm（本系统新增） | `<leader>t*` | 可以开**多个**终端来回切，支持下方/右侧/浮动 |

**toggleterm 的键**：

| 键 | 作用 |
|---|---|
| `<leader>tt` | 打开/关闭终端（当前目录） |
| `<leader>th` | 终端开在**下方**（横向，20 行高） |
| `<leader>tv` | 终端开在**右侧**（纵向，45% 宽） |
| `<leader>tf` | 终端**浮动**在中间（80% × 75%，圆角边框） |
| `<leader>t1` / `t2` / `t3` | 第 1 / 2 / 3 个终端，独立互不干扰 |

**为什么要多个终端**：一个跑 `go run`、一个跑测试、一个留着敲命令，
`<leader>t1`/`<leader>t2` 来回切，不用反复退出重开。

**终端里怎么操作**：

| 键 | 作用 |
|---|---|
| `<Esc>` | 退出输入模式（回到 normal，可以移动光标、翻屏） |
| `i` 或 `a` | 回到输入模式 |
| `<C-h/j/k/l>` | 直接切到别的分屏（和普通窗口一致） |
| `<leader>w` | 保存当前文件 |
| `<leader>tt` / `<leader>t1` | 关闭 / 切走 |

> 记住 **`<Esc>` 退出输入**这一个就够用了。原生的 `<C-\><C-n>` 也能用，
> 但没必要记——我已经把 `<Esc>` 映射好了。

### Trouble（诊断列表）

Trouble 是 LazyVim 自带的，**不需要额外装**。它把诊断、TODO、符号、quickfix
等内容整理成可浏览的列表。

| 键 | 作用 |
|---|---|
| `<leader>xx` | 全部诊断（整个项目） |
| `<leader>xX` | 当前文件的诊断 |
| `<leader>xt` | TODO 列表 |
| `<leader>xT` | TODO / FIX / FIXME |
| `<leader>cs` | 当前文件的符号大纲 |
| `<leader>cS` | LSP 引用 / 定义列表 |
| `<leader>xL` | Location List |
| `<leader>xQ` | Quickfix List |
| `[q` / `]q` | 列表里跳到上一个 / 下一个（列表没开时走 quickfix） |
| `q` | 关闭 Trouble 窗口 |

**典型用法**：`<leader>xx` 看整个项目报什么错，光标停在某条上按 `<CR>` 直接跳过去。

### 剪贴板

`y` 复制的内容会进入 **Windows 剪贴板**，可以直接在 Windows 程序里 `Ctrl+V`。
反之 Windows 里复制的内容，nvim 里 `p` 就能粘贴。

WSL 下走 `wl-copy`（WSLg）或 `xsel`，两者都已安装。

> 从 SSH 连进来的会话会自动关闭剪贴板同步，避免卡顿。

---

## 十四、出问题了怎么办

| 现象 | 原因 / 处理 |
|---|---|
| 图标显示成方框 | 终端字体不是 Nerd Font。检查 Windows Terminal 设置为 `JetBrainsMono Nerd Font Mono` |
| `:Lazy update` 报权限错误 | 插件和锁文件都归你自己，正常不该报。若报错，检查 `~/.local/share/nvim` 与 `~/.local/state/nvim` 是否可写 |
| 想装新插件 | 不需要 root：`~/.config/nvim/lua/plugins/` 放你自己的 spec（等于接管整份配置），或让管理员加进系统配置 |
| 装插件 / 更新特别慢 | 退出后在启动时加镜像：`GITHUB_MIRROR=https://ghfast.top nvim`，本次会话里的 git 都走镜像 |
| 装了系统配置但我这边没变化 | 你有 `~/.config/nvim`，它优先于 `/etc/xdg/nvim`。二选一 |
| `No specs found for module "lazyvim.plugins"` | 插件库残缺，`:Lazy restore`；仍不行就 `rm -rf ~/.local/share/nvim/lazy` 重开 |
| Go 没有补全、调试提示缺 dlv | 重跑 `sudo bash install.sh` 会补 Go+gopls+dlv；或 `go install github.com/go-delve/delve/cmd/dlv@latest` |
| 某个 LSP 没启动 | 用 `<leader>cl` 看当前文件的服务器，或 `:checkhealth lsp` |
| 想重启 LSP | `:lua vim.lsp.stop_client(vim.lsp.get_clients())` 后重新打开文件 |
| 想回退到旧配置 | 用 `nvim-classic` 命令 |
| 想看所有键位 | `<leader>` 停手，或 `<leader>sk` 搜索 |
| 想看当前文件类型的键位 | `<leader>?` |

### 自检命令

```bash
# 插件是否都装好了
nvim --headless -c 'lua local p=require("lazy.core.config").plugins
  local n=0 for _ in pairs(p) do n=n+1 end
  io.stdout:write("declared="..n.."\n") io.stdout:flush()' -c 'qa!'
# 干净克隆期望 51（有个人 spec 会更多），只有十几个说明没装齐

# 健康检查
nvim +checkhealth
```

---

## 十五、进一步学习

| 主题 | 怎么看 |
|---|---|
| LazyVim 全部键位 | `<leader>sk` 搜索，或访问 lazyvim.org/keymaps |
| 某个插件的文档 | `:help 插件名`，例如 `:help telescope` |
| atone 撤销树 | `:help atone` 或 `:Atone help` |
| 本系统的实现细节 | [README.md](./README.md) |
