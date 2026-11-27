#!/usr/bin/env bash
# =============================================================================
# 系统级 Neovim 配置安装脚本（LazyVim + Flash + which-key，全用户共享）
#
#   用法：sudo bash install.sh
#
# 目标布局：
#   /etc/xdg/nvim                    LazyVim 系统默认配置（root:root，只读）
#   /etc/xdg/nvim-classic            旧的手写配置，命令 `nvim-classic` 打开
#   /usr/local/share/nvim/lazy       全用户共享的插件库（root:root，只读）
#   /usr/local/share/nvim/site       treesitter parser/queries（root 编译，全用户复用）
#   /opt/lua-language-server         Lua LSP
#   /usr/local/bin/{lua-language-server,ruff,stylua,marksman,gofumpt,goimports,golangci-lint}
#
# 重复执行安全（幂等）。
#
# 重要实现约束（都是实测踩过的坑，改动前请先读）：
#   1. LuaLS 的 tarball 顶层同时含 bin/ 与根级 main.lua，
#      不能 --strip-components=1，否则报 `(main.lua):85: cannot open /opt/main.lua`。
#   2. LuaLS 不能用 symlink 安装：它靠 argv[0] 定位运行时文件，
#      symlink 会解析到 /usr/local/bin 而找不到 main.lua。必须用包装脚本。
#   3. LuaLS 默认把日志/缓存写进安装目录，非 root 用户会崩在
#      `create_directories: "/opt/lua-language-server/log/cache/<pid>": Permission denied`。
#      配置侧已用 --logpath 指向各用户自己的 stdpath("state")，见 plugins/lsp.lua。
#   4. marksman 是 .NET 单文件程序，缺 libicu 会崩。用
#      DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1 包装脚本绕过（不需要 apt 装 libicu）。
#   5. 大仓库 git clone 在本网络会 `fatal: early EOF`。一律 --depth 1，
#      失败则回落到 codeload tarball。
#   6. headless 下 nvim 的 print() 常被吞，探针请用 io.stdout:write + flush。
# =============================================================================
set -Eeuo pipefail

STAMP="$(date +%Y%m%d-%H%M%S)"
LOG="/var/log/nvim-system-install.log"
SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

SHARED_LAZY=/usr/local/share/nvim/lazy
SHARED_SITE=/usr/local/share/nvim/site
SYS_CONF=/etc/xdg/nvim
OLD_CONF=/etc/xdg/nvim-classic
DOC_DIR=/usr/local/share/doc/nvim-system

LUA_LS_VER=3.19.2
RUFF_VER=0.17.5
STYLUA_VER=2.6.0
MARKSMAN_VER=2026-02-08

say()  { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
ok()   { printf '\033[1;32m  ✓ %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m  ! %s\033[0m\n' "$*"; }

[[ $EUID -eq 0 ]] || { echo "请用 root 运行：sudo bash $0"; exit 1; }

exec > >(tee -a "$LOG") 2>&1
say "安装开始 $(date)  日志：$LOG"

# -----------------------------------------------------------------------------
# 0. 备份旧配置并转成 nvim-classic
# -----------------------------------------------------------------------------
say "步骤 1/7  备份旧系统配置 → $OLD_CONF"
if [[ -f "$SYS_CONF/init.lua" ]] && ! grep -q 'LazyVim\|lazyvim\|config.lazy' "$SYS_CONF/init.lua" 2>/dev/null; then
  rm -rf "$OLD_CONF"
  cp -a "$SYS_CONF" "$OLD_CONF"
  cp -a "$SYS_CONF/init.lua" "$SYS_CONF/init.lua.bak.$STAMP"
  ok "旧配置已复制到 $OLD_CONF（原位保留 $SYS_CONF/init.lua.bak.$STAMP）"
elif [[ -d "$OLD_CONF" ]]; then
  ok "$OLD_CONF 已存在，跳过"
else
  warn "未发现旧配置，跳过备份"
fi

# -----------------------------------------------------------------------------
# 1. 部署系统级 LazyVim 配置
# -----------------------------------------------------------------------------
say "步骤 2/7  部署 LazyVim 配置 → $SYS_CONF"
mkdir -p "$SYS_CONF"
rm -rf "$SYS_CONF/lua/config" "$SYS_CONF/lua/plugins"
# 仓库根就是配置根（便于 git clone <repo> ~/.config/nvim 直接用）
cp -a "$SRC_DIR/init.lua" "$SRC_DIR/lua" "$SYS_CONF/"
[[ -f "$SRC_DIR/lazy-lock.json" ]] && cp -a "$SRC_DIR/lazy-lock.json" "$SYS_CONF/" || true

# 清理 Windows 挂载带来的 CRLF
find "$SYS_CONF" -type f -name '*.lua' -exec sed -i 's/\r$//' {} +
[[ -d "$OLD_CONF" ]] && find "$OLD_CONF" -type f -name '*.lua' -exec sed -i 's/\r$//' {} + || true
chown -R root:root "$SYS_CONF" 2>/dev/null || true
[[ -d "$OLD_CONF" ]] && chown -R root:root "$OLD_CONF" 2>/dev/null || true
find "$SYS_CONF" -type d -exec chmod 755 {} +
find "$SYS_CONF" -type f -exec chmod 644 {} +
[[ -d "$OLD_CONF" ]] && { find "$OLD_CONF" -type d -exec chmod 755 {} +; find "$OLD_CONF" -type f -exec chmod 644 {} +; }
ok "配置已部署"

# -----------------------------------------------------------------------------
# 2. 系统级 LSP 服务器 / 格式化工具
# -----------------------------------------------------------------------------
say "步骤 3/7  安装系统级 LSP 与格式化工具"

install_lua_ls() {
  if command -v lua-language-server >/dev/null 2>&1; then
    ok "lua-language-server 已存在：$(command -v lua-language-server)"; return
  fi
  local tmp; tmp="$(mktemp -d)"
  local url="https://github.com/LuaLS/lua-language-server/releases/download/${LUA_LS_VER}/lua-language-server-${LUA_LS_VER}-linux-x64.tar.gz"
  if ! curl -fsSL --max-time 900 --retry 2 "$url" -o "$tmp/lua-ls.tar.gz"; then
    warn "lua-language-server 下载失败，跳过 LSP:lua"; rm -rf "$tmp"; return
  fi
  rm -rf /opt/lua-language-server
  mkdir -p /opt/lua-language-server
  # 注意：不加 --strip-components（会剥掉 bin/），见文件头约束 1
  tar -xzf "$tmp/lua-ls.tar.gz" -C /opt/lua-language-server
  # 注意：用包装脚本而非 symlink，见文件头约束 2
  cat > /usr/local/bin/lua-language-server <<'EOF'
#!/bin/sh
exec /opt/lua-language-server/bin/lua-language-server "$@"
EOF
  chmod 755 /usr/local/bin/lua-language-server
  rm -rf "$tmp"
  ok "lua-language-server ${LUA_LS_VER} → /opt/lua-language-server"
}

install_ruff() {
  if command -v ruff >/dev/null 2>&1; then ok "ruff 已存在：$(ruff --version)"; return; fi
  local tmp; tmp="$(mktemp -d)"
  if ! curl -fsSL --max-time 600 --retry 2 \
      "https://github.com/astral-sh/ruff/releases/download/${RUFF_VER}/ruff-x86_64-unknown-linux-gnu.tar.gz" \
      -o "$tmp/ruff.tgz"; then
    warn "ruff 下载失败，跳过"; rm -rf "$tmp"; return
  fi
  tar -xzf "$tmp/ruff.tgz" -C "$tmp"
  install -m 755 "$(find "$tmp" -type f -name ruff -perm -u+x | head -1)" /usr/local/bin/ruff
  rm -rf "$tmp"
  ok "ruff $(ruff --version)"
}

install_stylua() {
  if command -v stylua >/dev/null 2>&1; then ok "stylua 已存在：$(stylua --version)"; return; fi
  local tmp; tmp="$(mktemp -d)"
  if ! curl -fsSL --max-time 600 --retry 2 \
      "https://github.com/JohnnyMorganz/StyLua/releases/download/v${STYLUA_VER}/stylua-linux-x86_64.zip" \
      -o "$tmp/stylua.zip"; then
    warn "stylua 下载失败，跳过"; rm -rf "$tmp"; return
  fi
  unzip -qo "$tmp/stylua.zip" -d "$tmp"
  install -m 755 "$tmp/stylua" /usr/local/bin/stylua
  rm -rf "$tmp"
  ok "stylua $(stylua --version)"
}

install_marksman() {
  if command -v marksman >/dev/null 2>&1; then ok "marksman 已存在：$(marksman --version 2>/dev/null || echo '?')"; return; fi
  local tmp; tmp="$(mktemp -d)"
  if ! curl -fsSL --max-time 900 --retry 2 \
      "https://github.com/artempyanykh/marksman/releases/download/${MARKSMAN_VER}/marksman-linux-x64" \
      -o "$tmp/marksman"; then
    warn "marksman 下载失败，跳过 LSP:markdown"; rm -rf "$tmp"; return
  fi
  mkdir -p /opt/marksman
  install -m 755 "$tmp/marksman" /opt/marksman/marksman
  # 注意：.NET 单文件程序缺 libicu 会崩，用 invariant globalization 绕过，见文件头约束 4
  cat > /usr/local/bin/marksman <<'EOF'
#!/bin/sh
export DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1
exec /opt/marksman/marksman "$@"
EOF
  chmod 755 /usr/local/bin/marksman
  rm -rf "$tmp"
  ok "marksman ${MARKSMAN_VER} → /opt/marksman（DOTNET invariant globalization）"
}

install_go_tools() {
  if ! command -v go >/dev/null 2>&1; then warn "未找到 go，跳过 go 工具链"; return; fi
  local gobin=/usr/local/bin
  export PATH="/usr/local/go/bin:$PATH"
  export GOBIN="$gobin"
  export GOPROXY="${GOPROXY:-https://goproxy.cn,direct}"
  for t in mvdan.cc/gofumpt@latest golang.org/x/tools/cmd/goimports@latest; do
    local bin=${t%%@*}; bin=${bin##*/}
    if [[ -x "$gobin/$bin" ]]; then ok "$bin 已存在"; continue; fi
    go install "$t" && ok "$bin → $gobin/$bin" || warn "$bin 安装失败（可忽略）"
  done
  # golangci-lint 不在 go install 的推荐路径上，走 release 压缩包
  if ! command -v golangci-lint >/dev/null 2>&1; then
    local v tmp; v="$(curl -fsSL --max-time 60 \
      https://api.github.com/repos/golangci/golangci-lint/releases/latest \
      | grep -o '"tag_name": *"v[^"]*"' | head -1 | sed 's/.*"v//;s/"//')"
    if [[ -n "$v" ]]; then
      tmp="$(mktemp -d)"
      if curl -fsSL --max-time 900 --retry 2 \
          "https://github.com/golangci/golangci-lint/releases/download/v${v}/golangci-lint-${v}-linux-amd64.tar.gz" \
          -o "$tmp/g.tgz"; then
        tar -xzf "$tmp/g.tgz" -C "$tmp"
        install -m 755 "$(find "$tmp" -type f -name golangci-lint | head -1)" /usr/local/bin/golangci-lint
        ok "golangci-lint $(/usr/local/bin/golangci-lint --version 2>&1 | head -1)"
      else
        warn "golangci-lint 下载失败（Go 项目的 lint 会不可用，可忽略）"
      fi
      rm -rf "$tmp"
    fi
  else
    ok "golangci-lint 已存在"
  fi
}

install_hadolint() {
  if command -v hadolint >/dev/null 2>&1; then ok "hadolint 已存在"; return; fi
  # apt 里没有 hadolint，只能取 release 二进制
  local v tmp
  v="$(curl -fsSL --max-time 60 https://api.github.com/repos/hadolint/hadolint/releases/latest \
    | grep -o '"tag_name": *"v[^"]*"' | head -1 | sed 's/.*"v//;s/"//')"
  [[ -n "$v" ]] || { warn "拿不到 hadolint 版本号，跳过"; return; }
  tmp="$(mktemp -d)"
  if curl -fsSL --max-time 600 --retry 2 \
      "https://github.com/hadolint/hadolint/releases/download/v${v}/hadolint-linux-x86_64" \
      -o "$tmp/hadolint"; then
    install -m 755 "$tmp/hadolint" /usr/local/bin/hadolint
    ok "hadolint $(/usr/local/bin/hadolint --version 2>&1 | head -1)"
  else
    warn "hadolint 下载失败（Dockerfile lint 会不可用，可忽略）"
  fi
  rm -rf "$tmp"
}

install_npm_tools() {
  if ! command -v npm >/dev/null 2>&1; then warn "未找到 npm，跳过 Node LSP"; return; fi
  local pkgs=(basedpyright bash-language-server yaml-language-server
              vscode-langservers-extracted dockerfile-language-server-nodejs)
  for p in "${pkgs[@]}"; do
    if npm ls -g --depth=0 "$p" >/dev/null 2>&1; then ok "$p 已安装"; continue; fi
    npm install -g --no-fund --no-audit "$p" >/dev/null 2>&1 && ok "$p" || warn "$p 安装失败"
  done
}

# Nerd Font：Neovim 的图标（devicons / lualine / neo-tree / telescope）需要它。
# 终端侧（Windows Terminal）本来就要装一份；WSL 内部再装一份是为了让
# fc-list / fc-match 能解析到，图形界面（WSLg）和 GUI 版 nvim 才不会出现方框。
# 首选直接从 Windows 的 Fonts 目录复制（零下载、版本与终端完全一致），
# 找不到再退回 GitHub release。
install_nerd_font() {
  local dst=/usr/local/share/fonts/nerd-fonts
  if compgen -G "$dst/*.ttf" >/dev/null 2>&1; then
    ok "Nerd Font 已存在：$(ls -1 "$dst" | wc -l) 个 ttf"; return
  fi
  mkdir -p "$dst"

  # 路径 1：复用 Windows 已装的 Nerd Font（推荐，无需联网）
  local src cand n=0
  for src in /mnt/c/Windows/Fonts /mnt/c/Users/*/AppData/Local/Microsoft/Windows/Fonts; do
    [[ -d "$src" ]] || continue
    for cand in "$src"/*NerdFont*.ttf; do
      [[ -f "$cand" ]] || continue
      cp -f "$cand" "$dst/" 2>/dev/null && n=$((n + 1))
    done
    [[ "$n" -gt 0 ]] && break
  done

  # 路径 2：Windows 侧没有，从 GitHub release 下载 JetBrainsMono
  if [[ "$n" -eq 0 ]]; then
    local v tmp
    v="$(curl -fsSL --max-time 60 https://api.github.com/repos/ryanoasis/nerd-fonts/releases/latest \
      | grep -o '"tag_name": *"v[^"]*"' | head -1 | sed 's/.*"v//;s/"//')"
    if [[ -n "$v" ]]; then
      tmp="$(mktemp -d)"
      if curl -fsSL --max-time 900 --retry 2 \
          "https://github.com/ryanoasis/nerd-fonts/releases/download/v${v}/JetBrainsMono.tar.xz" \
          -o "$tmp/f.tar.xz"; then
        tar -xJf "$tmp/f.tar.xz" -C "$dst" && n="$(ls -1 "$dst"/*.ttf 2>/dev/null | wc -l)"
      fi
      rm -rf "$tmp"
    fi
  fi

  if [[ "${n:-0}" -gt 0 ]]; then
    # 统一权限，并刷新字体缓存（不刷新的话 fc-match 找不到）
    chown -R root:root "$dst"
    chmod -R a+rX "$dst"
    fc-cache -f >/dev/null 2>&1 || true
    ok "Nerd Font → $dst（${n} 个 ttf）：$(fc-list : family | grep -i nerd | head -2 | tr '\n' ' ')"
  else
    warn "Nerd Font 安装失败（图标会显示成方框；可在 Windows 侧装 JetBrainsMono Nerd Font 后重跑本脚本）"
  fi
}

install_lua_ls
install_ruff
install_stylua
install_marksman
install_go_tools
install_hadolint
install_npm_tools
install_nerd_font

# wl-clipboard：WSLg 下 nvim 的 unnamedplus 剪贴板走 wl-copy（最快的路径，
# provider 优先级见 $VIMRUNTIME/autoload/provider/clipboard.vim:238-251）。
# 装不上也不致命：会退回 xsel / xclip。
if apt-get install -y -qq shfmt shellcheck wl-clipboard >/dev/null 2>&1; then
  ok "shfmt / shellcheck / wl-clipboard（apt）"
else
  warn "shfmt/shellcheck/wl-clipboard 安装失败（可忽略，剪贴板会退回 xsel）"
fi

# -----------------------------------------------------------------------------
# 3. 共享目录骨架
# -----------------------------------------------------------------------------
say "步骤 4/7  创建共享目录"
mkdir -p "$SHARED_LAZY" "$SHARED_SITE"/{parser,queries}
ok "$SHARED_LAZY / $SHARED_SITE"

# -----------------------------------------------------------------------------
# 4. 预装 LazyVim 全量插件到共享库
# -----------------------------------------------------------------------------
say "步骤 5/7  预装插件到共享库（首次约 3-8 分钟）"
export HOME=/root
export XDG_CONFIG_DIRS=/etc/xdg

# 大仓库 clone 在本网络会 early EOF，一律浅克隆 + tarball 兜底
clone_plugin() {
  local name="$1" url="$2"
  [[ -d "$SHARED_LAZY/$name" && -n "$(ls -A "$SHARED_LAZY/$name" 2>/dev/null | grep -v '^\.git$' || true)" ]] && return 0
  rm -rf "$SHARED_LAZY/$name"
  if git clone --depth 1 --single-branch "$url" "$SHARED_LAZY/$name" 2>/dev/null; then
    return 0
  fi
  # 回落：codeload tarball（无 .git，lazy 更新时会视为非 git 仓库）
  # 注意：main 与 master 都要试 —— Comment.nvim / nvim-web-devicons 是 master。
  local repo tmp br src
  repo="$(echo "$url" | sed 's#https://github.com/##; s#\.git$##')"
  tmp="$(mktemp -d)"
  for br in main master; do
    if curl -fsSL --max-time 900 --retry 2 \
        "https://codeload.github.com/${repo}/tar.gz/refs/heads/${br}" -o "$tmp/p.tgz" 2>/dev/null \
        && [[ -s "$tmp/p.tgz" ]]; then
      tar -xzf "$tmp/p.tgz" -C "$tmp"
      src="$(find "$tmp" -maxdepth 1 -type d -name "${repo##*/}-*" 2>/dev/null | head -1)"
      if [[ -n "$src" ]]; then
        cp -a "$src" "$SHARED_LAZY/$name"
        break
      fi
    fi
  done
  rm -rf "$tmp"
}

clone_plugin lazy.nvim https://github.com/folke/lazy.nvim.git

# 让 nvim 按配置把全部插件（含 extras）同步下来。
# NVIM_NO_AUTOINSTALL 必须清空，否则 lazy 不会自动装缺失插件。
env -u NVIM_NO_AUTOINSTALL nvim --headless "+Lazy! sync" +qa 2>&1 | tail -20 || warn "Lazy sync 有部分失败，继续"
env -u NVIM_NO_AUTOINSTALL nvim --headless "+Lazy! sync" +qa 2>&1 | tail -5 || true
ok "插件同步完成，共 $(ls -1 "$SHARED_LAZY" | wc -l) 个"

# snacks.nvim 是 LazyVim 核心强依赖；它的 clone 最容易 early EOF 且失败后只剩 .git。
# 这里显式体检，缺内容就补。
if [[ -z "$(ls -A "$SHARED_LAZY/snacks.nvim" 2>/dev/null | grep -v '^\.git$' || true)" ]]; then
  warn "snacks.nvim 内容缺失，改用 tarball 补装"
  clone_plugin snacks.nvim https://github.com/folke/snacks.nvim.git
fi
ok "snacks.nvim 文件数：$(find "$SHARED_LAZY/snacks.nvim" -type f -not -path '*/.git/*' 2>/dev/null | wc -l)"

# 逐插件体检：任何目录只有 .git 或 0 文件都要重装
#
# 实测背景：普通用户若对共享库有写权限（例如手工 chmod 过），
# lazy.nvim 在某些收尾路径上会把目录清成空壳（只留一个空目录）。
# 正常权限（root:root 755）下不会发生，但装机脚本必须能自愈。
for d in "$SHARED_LAZY"/*/; do
  [[ -d "$d" ]] || continue
  name="$(basename "$d")"
  n="$(find "$d" -type f -not -path '*/.git/*' 2>/dev/null | wc -l)"
  if [[ "$n" -eq 0 ]]; then
    warn "$name 有 0 个文件，重装"
    # 先取 remote url，再删目录 —— 删完就取不到了（原脚本的 bug）
    url="$(git -C "$d" config --get remote.origin.url 2>/dev/null || true)"
    rm -rf "$d"
    if [[ -z "$url" ]]; then
      # 无 .git 的（tarball 装法）从已知映射回填
      case "$name" in
        atone.nvim)        url=https://github.com/XXiaoA/atone.nvim.git ;;
        snacks.nvim)       url=https://github.com/folke/snacks.nvim.git ;;
        Comment.nvim)      url=https://github.com/numToStr/Comment.nvim.git ;;
        cmp-nvim-lua)      url=https://github.com/hrsh7th/cmp-nvim-lua.git ;;
        nvim-web-devicons) url=https://github.com/nvim-tree/nvim-web-devicons.git ;;
        toggleterm.nvim)   url=https://github.com/akinsho/toggleterm.nvim.git ;;
      esac
    fi
    [[ -n "$url" ]] && clone_plugin "$name" "$url" || warn "$name 无已知来源，跳过"
  fi
done

# atone.nvim（撤销树）用 `cmd = "Atone"` 懒加载。Lazy sync 只负责 spec 里
# 由 import 声明过的仓库，atone 是我们自定义的 spec，这里显式补装，
# 否则首次按 <leader>uU 会报 plugin not installed。
# 用 tarball 装（无 .git）：git clone 本仓库实测报 GnuTLS recv error (-110)。
if [[ ! -d "$SHARED_LAZY/atone.nvim/lua/atone" ]]; then
  warn "atone.nvim 缺失，补装"
  clone_plugin atone.nvim https://github.com/XXiaoA/atone.nvim.git
fi
ok "atone.nvim 文件数：$(find "$SHARED_LAZY/atone.nvim" -type f -not -path '*/.git/*' 2>/dev/null | wc -l)"

# toggleterm.nvim（可切换终端）用 cmd = {"ToggleTerm","TermExec"} 懒加载，
# 但它不是 LazyVim extra，Lazy sync 不会装它，必须显式补。
# 注意 Trouble 不需要这一步：它已在 LazyVim 核心（plugins/editor.lua:205-255）。
if [[ ! -d "$SHARED_LAZY/toggleterm.nvim/lua/toggleterm" ]]; then
  warn "toggleterm.nvim 缺失，补装"
  clone_plugin toggleterm.nvim https://github.com/akinsho/toggleterm.nvim.git
fi
ok "toggleterm.nvim 文件数：$(find "$SHARED_LAZY/toggleterm.nvim" -type f -not -path '*/.git/*' 2>/dev/null | wc -l)"

# telescope-fzf-native 是 C 扩展，必须在共享库里预先编译好。
# 不编译的后果：LazyVim plugins/extras/editor/telescope.lua:67-70 的
#   enabled = build_cmd ~= nil
# 会让整条 dependency 被禁用，telescope 退回纯 Lua 排序（正确但慢），
# 而且每次加载都会尝试 lazy.build() —— 普通用户对 shared 库没有写权限，必然失败。
if [[ -d "$SHARED_LAZY/telescope-fzf-native.nvim" ]]; then
  if [[ ! -f "$SHARED_LAZY/telescope-fzf-native.nvim/build/libfzf.so" ]]; then
    if command -v make >/dev/null 2>&1 && command -v cc >/dev/null 2>&1; then
      make -C "$SHARED_LAZY/telescope-fzf-native.nvim" >/dev/null 2>&1 \
        && ok "telescope-fzf-native 已编译（$(stat -c%s "$SHARED_LAZY/telescope-fzf-native.nvim/build/libfzf.so") 字节）" \
        || warn "telescope-fzf-native 编译失败（不影响使用，排序会退回 Lua 实现）"
    else
      warn "缺少 make/cc，跳过 telescope-fzf-native 编译"
    fi
  else
    ok "telescope-fzf-native 已编译"
  fi
fi
# -----------------------------------------------------------------------------
say "步骤 6/7  编译 treesitter parser（共享，全用户复用）"
LANGS="bash c diff html javascript jsdoc json lua luadoc luap markdown markdown_inline printf python query regex toml tsx typescript vim vimdoc xml yaml go gomod gosum dockerfile gitignore gitcommit"

# install_dir 由 plugins/treesitter.lua 指定为 $SHARED_SITE
env -u NVIM_NO_AUTOINSTALL nvim --headless -c "lua
  local ok, TS = pcall(require, 'nvim-treesitter')
  if not ok then
    io.stdout:write('nvim-treesitter 未加载，跳过 parser 编译\n')
  else
    local langs = vim.split('${LANGS}', '%s+', { trimempty = true })
    if TS.install then
      TS.install(langs, { summary = true }):wait(900000)
    else
      vim.cmd('TSInstallSync ' .. table.concat(langs, ' '))
    end
  end
" -c "qa!" 2>&1 | tail -12 || warn "部分 parser 编译失败"
ok "parser 数量：$(ls -1 "$SHARED_SITE/parser" 2>/dev/null | wc -l)"

# -----------------------------------------------------------------------------
# 6. 生成 lockfile（lazy 的 :Lazy lock 在 headless 下写不全）
# -----------------------------------------------------------------------------
say "步骤 6.5/7  生成 lazy-lock.json"
env -u NVIM_NO_AUTOINSTALL nvim --headless -c "lua
  local lazy = require('lazy.core.config')
  local out = {}
  for name, p in pairs(lazy.plugins) do
    if p.dir and vim.fn.isdirectory(p.dir) == 1 then
      local sha = vim.fn.systemlist({ 'git', '-C', p.dir, 'rev-parse', 'HEAD' })[1]
      local br = vim.fn.systemlist({ 'git', '-C', p.dir, 'branch', '--show-current' })[1]
      if sha and sha:match('^%x+$') then
        if not br or br == '' then
          for _, l in ipairs(vim.fn.systemlist({ 'git', '-C', p.dir, 'remote', 'show', 'origin' })) do
            local b = l:match('HEAD branch: (%S+)'); if b then br = b end
          end
        end
        out[name] = { branch = br ~= '' and br or 'main', commit = sha }
      end
    end
  end
  local f = assert(io.open('/etc/xdg/nvim/lazy-lock.json', 'w'))
  f:write(vim.json.encode(out)); f:close()
  io.stdout:write('lockfile: ' .. vim.tbl_count(out) .. ' 个插件\n')
" -c "qa!" 2>&1 | grep -a lockfile || warn "lockfile 生成失败（不影响使用）"

# -----------------------------------------------------------------------------
# 7. nvim-classic 包装脚本
# -----------------------------------------------------------------------------
say "步骤 7/7  安装 nvim-classic 包装脚本"
cat > /usr/local/bin/nvim-classic <<'EOF'
#!/bin/sh
# 用旧的手写配置（/etc/xdg/nvim-classic）启动 Neovim
NVIM_APPNAME=nvim-classic exec /usr/local/bin/nvim "$@"
EOF
chmod 755 /usr/local/bin/nvim-classic
ok "/usr/local/bin/nvim-classic"

# -----------------------------------------------------------------------------
# 7.5 部署使用手册（/usr/local/share/doc/nvim-system）
#
# 手册放在这里而不是 /etc/xdg/nvim 里，原因是：
#   - /etc/xdg/nvim 是 Neovim 的 runtimepath 目录，塞 md 文件会被当作
#     runtime 文件扫描，没有必要；
#   - 用户平时用 less / cat 或 nvim 直接打开更方便，也能被 <leader>uH 命中。
# -----------------------------------------------------------------------------
say "步骤 7.5/7  部署使用手册 → $DOC_DIR"
install -d -m755 -o root -g root "$DOC_DIR"
for f in USAGE.md README.md; do
  if [[ -f "$SRC_DIR/$f" ]]; then
    install -m644 -o root -g root "$SRC_DIR/$f" "$DOC_DIR/$f"
    ok "$DOC_DIR/$f"
  else
    warn "源目录缺少 $f，跳过"
  fi
done

# -----------------------------------------------------------------------------
# 8. 权限收敛：root 所有 + 全局可读
# -----------------------------------------------------------------------------
say "收紧权限"
chown -R root:root "$SHARED_LAZY" "$SHARED_SITE" "$SYS_CONF" /opt/lua-language-server 2>/dev/null || true
[[ -d "$OLD_CONF" ]] && chown -R root:root "$OLD_CONF" 2>/dev/null || true
[[ -d /opt/marksman ]] && chown -R root:root /opt/marksman 2>/dev/null || true
chmod -R a+rX "$SHARED_LAZY" "$SHARED_SITE" "$SYS_CONF"
[[ -d "$OLD_CONF" ]] && chmod -R a+rX "$OLD_CONF" || true
ok "权限已设置为 root:root + 全局可读"

# -----------------------------------------------------------------------------
# 9. 冒烟测试
# -----------------------------------------------------------------------------
say "冒烟测试（以非 root 用户验证配置可加载）"
PROBE_USER="$(awk -F: '$3>=1000 && $3<65534 && $7 !~ /nologin|false/ {print $1; exit}' /etc/passwd)"
if [[ -n "$PROBE_USER" ]]; then
  D="$(mktemp -d)"; chmod 755 "$D"
  printf 'local M = {}\nreturn M\n' > "$D/a.lua"
  cat > "$D/c.lua" <<'LUA'
local p = require("lazy.core.config").plugins
local n = 0; for _ in pairs(p) do n = n + 1 end
local ok = p["LazyVim"] ~= nil and p["flash.nvim"] ~= nil and p["which-key.nvim"] ~= nil and n > 30
io.stdout:write((ok and "SMOKE PASS" or "SMOKE FAIL") .. " declared=" .. n .. "\n")
io.stdout:flush(); vim.cmd("qa!")
LUA
  chmod -R a+rX "$D"
  R="$(sudo -u "$PROBE_USER" bash -lc "cd '$D' && timeout 90 nvim --headless a.lua -c 'luafile $D/c.lua' 2>&1" | grep -a SMOKE | head -1)"
  [[ "${R:0:10}" == "SMOKE PASS" ]] && ok "$PROBE_USER: $R" || warn "$PROBE_USER: ${R:-无输出}"
  rm -rf "$D"
else
  warn "找不到可用的非 root 用户，跳过冒烟测试"
fi

say "安装完成 ✓"
cat <<EOF

  使用方式：
    nvim             → LazyVim（系统默认，全用户共享插件库）
    nvim-classic     → 旧的手写配置

  升级插件（需要 root）：
    sudo -i nvim  →  :Lazy update  →  :TSUpdate  →  :qa

  日志：$LOG
EOF
