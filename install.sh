#!/usr/bin/env bash
# =============================================================================
# 系统级 Neovim 配置安装脚本（LazyVim + Flash + which-key）
#
#   用法：sudo bash install.sh [--check]
#         --check   只体检，不安装（新机器上先跑这个，30 秒出结论）
#
#   网络：默认直连 GitHub。链路慢时先设镜像（脚本下载 + 预热时的 git clone）：
#         GITHUB_MIRROR=https://ghfast.top sudo -E bash install.sh
#
#   本脚本不再假设机器上已有这些，缺了会自己装或明确失败：
#     neovim（<0.11 就换新）、tree-sitter CLI（没有它 parser 编译静默失败 0 个）、
#     go（<1.22 就换新，gopls/dlv 靠它装）、gopls、dlv
#
# 目标布局（配置系统级、插件每用户）：
#   /etc/xdg/nvim                    LazyVim 系统默认配置（root:root，只读，全用户共用）
#   /etc/xdg/nvim-classic            旧的手写配置，命令 `nvim-classic` 打开
#   ~/.local/share/nvim/lazy         每个用户自己的插件库（可写，:Lazy update 不需要 root）
#   ~/.local/share/nvim/site         每个用户自己的 treesitter parser
#   /opt/lua-language-server         Lua LSP
#   /usr/local/go                    Go 工具链（官方 tarball）
#   /usr/local/bin/{nvim,tree-sitter,lua-language-server,ruff,stylua,marksman,go,gofmt,gofumpt,goimports,gopls,dlv}
#
# 为什么不再用"全系统共享只读插件库"：
#   共享库要求 root 预装、普通用户无写权限，一旦安装中断（库里只剩 lazy.nvim），
#   所有用户的配置会整体加载失败（No specs found for module lazyvim.plugins），
#   而且只读导致无法自愈。改成每用户插件后，首次启动自动装、坏了自己 :Lazy restore 就能修。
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
#   7. root 的 PATH 是 sudo 的 secure_path，看不到 /home/*/.local/bin。
#      脚本内一律用 $NVIM_BIN 绝对路径，绝不裸调 nvim。
# =============================================================================
set -Eeuo pipefail

STAMP="$(date +%Y%m%d-%H%M%S)"
LOG="/var/log/nvim-system-install.log"
SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

SYS_CONF=/etc/xdg/nvim
OLD_CONF=/etc/xdg/nvim-classic
DOC_DIR=/usr/local/share/doc/nvim-system
LEGACY_SHARED=/usr/local/share/nvim        # 旧方案的共享库，仅用于检测残留、提示清理

LUA_LS_VER=3.19.2
RUFF_VER=0.17.5
STYLUA_VER=2.6.0
MARKSMAN_VER=2026-02-08
GO_MIN=1.22                      # 低于这个版本的 go 会被换掉（gopls/dlv 要求）

NVIM_VER=v0.13.0                 # 配置要求 >=0.11（vim.uv + treesitter 主分支）
TS_CLI_VER=0.27.2                # nvim-treesitter 主分支编译 parser 必需
MIN_PLUGINS="${MIN_PLUGINS:-40}" # 少于这个数就算安装失败（装齐 50+ 个目录，含依赖）
EXPECT="$MIN_PLUGINS"           # 锁文件里的插件数，部署完成后按实际条目更新
GITHUB_MIRROR="${GITHUB_MIRROR:-}" # 例：https://ghfast.top（留空=直连）
NVIM_BIN=                        # 解析后的 nvim 绝对路径，全文只用它
FAIL=0
CHECK_ONLY=0

say()  { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
ok()   { printf '\033[1;32m  ✓ %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m  ! %s\033[0m\n' "$*"; }
bad()  { printf '\033[1;31m  ✗ %s\033[0m\n' "$*"; FAIL=$((FAIL + 1)); }
have() { command -v "$1" >/dev/null 2>&1; }

ver_ge() { # ver_ge 0.13.0 0.11 → 前者是否 >= 后者
  local a=${1//[!0-9.]/} b=${2//[!0-9.]/}
  [[ -z "$a" ]] && return 1
  local IFS=. i x y
  local -a A B
  read -r -a A <<<"$a"; read -r -a B <<<"$b"
  for i in 0 1 2; do
    x=${A[i]:-0}; y=${B[i]:-0}
    (( 10#$x > 10#$y )) && return 0
    (( 10#$x < 10#$y )) && return 1
  done
  return 0
}

mirror_url() { [[ -n "$GITHUB_MIRROR" ]] && printf '%s/%s' "${GITHUB_MIRROR%/}" "$1" || printf '%s' "$1"; }

# dl <url> <out> [timeout]：断点续传 + 重试；直连失败自动改走镜像
dl() {
  local url="$1" out="$2" tmo="${3:-900}"
  if curl -fsSL -C - --retry 3 --retry-delay 2 --connect-timeout 20 --max-time "$tmo" "$url" -o "$out"; then
    return 0
  fi
  [[ -z "$GITHUB_MIRROR" ]] && return 1
  warn "直连失败，改走镜像：$GITHUB_MIRROR"
  curl -fsSL -C - --retry 3 --retry-delay 2 --connect-timeout 20 --max-time "$tmo" \
    "$(mirror_url "$url")" -o "$out"
}

net_probe() { curl -sS -m 25 --connect-timeout 10 --retry 2 --retry-delay 2 -o /dev/null "$1" >/dev/null 2>&1; }

# 安装前体检：只读检查，发现阻塞项就退出，绝不"装到一半再说"
preflight() {
  say "步骤 0/8  安装前体检"
  FAIL=0

  case "$(uname -m)" in
    x86_64) ok "架构 x86_64" ;;
    *) bad "架构 $(uname -m)：本脚本只提供 x86_64 二进制" ;;
  esac

  local free_mb
  free_mb=$(df -Pk /usr/local 2>/dev/null | awk 'NR==2{print int($4/1024)}')
  if [[ -n "${free_mb:-}" ]]; then
    (( free_mb >= 1500 )) && ok "/usr/local 可用 ${free_mb}MB" || bad "/usr/local 仅剩 ${free_mb}MB（需要 ≥1.5GB）"
  fi

  if net_probe https://github.com; then
    ok "github.com 可达"
  elif [[ -n "$GITHUB_MIRROR" ]] && net_probe "$(mirror_url https://raw.githubusercontent.com/microsoft/vscode/main/README.md)"; then
    warn "github.com 直连不通，但镜像可达，后续下载会走 GITHUB_MIRROR"
  else
    bad "github.com 与镜像都不通：先解决网络，或设 GITHUB_MIRROR=https://ghfast.top"
  fi

  # 旧方案的残留：共享库已经不用了，但留在盘上会让 nvim 的默认 rtp
  # （/usr/local/share/nvim/site）带上残缺的 parser/queries，且白占空间。
  if [[ -d "$LEGACY_SHARED" ]]; then
    warn "检测到旧共享库残留 $LEGACY_SHARED（$(du -sh "$LEGACY_SHARED" 2>/dev/null | cut -f1)）：新方案不再使用，可删"
  fi

  # 个人配置优先于 /etc/xdg，装着它的人看到的是自己那份，不是本脚本部署的
  local u h found_personal=0
  while IFS=: read -r u _ uid _ _ h _; do
    [[ "$uid" =~ ^[0-9]+$ ]] || continue
    (( uid >= 1000 && uid < 65534 )) || continue
    if [[ -f "$h/.config/nvim/init.lua" ]]; then
      warn "用户 $u 有 $h/.config/nvim：优先级高于系统级，该用户不受本次安装影响"
      found_personal=1
    fi
  done < /etc/passwd
  (( found_personal == 0 )) || warn "以上用户如需系统配置，先自行移走 ~/.config/nvim"

  (( FAIL == 0 )) || { bad "有 $FAIL 个阻塞项，已中止。可先单独体检：sudo bash $0 --check"; exit 1; }
  ok "体检通过"
}

for a in "${@:-}"; do
  case "$a" in
    --check) CHECK_ONLY=1 ;;
    -h|--help) sed -n '2,40p' "$0"; exit 0 ;;
  esac
done

if [[ $EUID -ne 0 && $CHECK_ONLY -eq 0 ]]; then
  echo "请用 root 运行：sudo bash $0"
  exit 1
fi
if [[ $EUID -eq 0 ]]; then
  exec > >(tee -a "$LOG") 2>&1
fi

if (( CHECK_ONLY )); then
  say "体检模式（--check）：只检查，不安装"
  preflight
  say "结论"
  ok "没有阻塞项，可以执行：sudo bash $0"
  exit 0
fi

say "安装开始 $(date)  日志：$LOG"
preflight

# -----------------------------------------------------------------------------
# 0. 备份旧配置并转成 nvim-classic
# -----------------------------------------------------------------------------
say "步骤 1/8  备份旧系统配置 → $OLD_CONF"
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
say "步骤 2/8  部署 LazyVim 配置 → $SYS_CONF"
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
say "步骤 3/8  安装系统级 LSP 与格式化工具"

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

install_go() {
  if have go; then
    local v
    v="$(go version 2>/dev/null | grep -oE 'go[0-9]+\.[0-9]+(\.[0-9]+)?' | head -1 | sed 's/^go//')" || true
    if ver_ge "${v:-0}" "$GO_MIN"; then
      ok "go $v 已存在（$(command -v go)）"
      return 0
    fi
    warn "已有 go ${v:-?} 低于 $GO_MIN（gopls/dlv 需要），改装新版"
  fi

  # 版本：优先 golang.google.cn 的 JSON，其次阿里云镜像的目录列表，最后 go.dev。
  # （本机实测 go.dev 不通；阿里云 70MB 包约 1 分钟）
  local v="" tmp url
  v="$(curl -fsSL --max-time 30 https://golang.google.cn/dl/?mode=json 2>/dev/null \
    | grep -o '"version": *"go[0-9.]*"' | head -1 | sed 's/.*"go//;s/"//')" || true
  if [[ -z "$v" ]]; then
    v="$(curl -fsSL --max-time 30 https://mirrors.aliyun.com/golang/ 2>/dev/null \
      | grep -oE 'go1\.[0-9]+\.[0-9]+\.linux-amd64\.tar\.gz' | sort -V | tail -1 \
      | sed 's/^go//;s/\.linux-amd64\.tar\.gz$//')" || true
  fi
  if [[ -z "$v" ]]; then
    v="$(curl -fsSL --max-time 30 https://go.dev/dl/?mode=json 2>/dev/null \
      | grep -o '"version": *"go[0-9.]*"' | head -1 | sed 's/.*"go//;s/"//')" || true
  fi
  [[ -n "$v" ]] || { warn "拿不到 Go 版本号，跳过（Go 补全/调试将不可用）"; return 0; }

  tmp="$(mktemp -d)"
  for url in "https://mirrors.aliyun.com/golang/go${v}.linux-amd64.tar.gz" \
             "https://go.dev/dl/go${v}.linux-amd64.tar.gz" \
             "https://golang.google.cn/dl/go${v}.linux-amd64.tar.gz"; do
    if curl -fsSL --retry 2 --connect-timeout 20 --max-time 900 "$url" -o "$tmp/go.tgz"; then
      ok "Go 包来源：$url"
      break
    fi
    warn "下载失败，改用下一个源：$url"
  done
  [[ -s "$tmp/go.tgz" ]] || { rm -rf "$tmp"; warn "Go 下载失败，跳过（Go 补全/调试将不可用）"; return 0; }

  rm -rf /usr/local/go
  if ! tar -C /usr/local -xzf "$tmp/go.tgz"; then
    rm -rf "$tmp"
    warn "Go 解压失败，跳过"
    return 0
  fi
  rm -rf "$tmp"
  # 用包装脚本固定 GOROOT：go 靠可执行文件位置推断 GOROOT，符号链接在部分场景会算错
  cat > /usr/local/bin/go <<'EOF'
#!/bin/sh
export GOROOT=/usr/local/go
exec /usr/local/go/bin/go "$@"
EOF
  cat > /usr/local/bin/gofmt <<'EOF'
#!/bin/sh
exec /usr/local/go/bin/gofmt "$@"
EOF
  chmod 755 /usr/local/bin/go /usr/local/bin/gofmt
  ok "go $(/usr/local/bin/go version | awk '{print $3}') → /usr/local/go"
}

# Go 工具链：gofumpt / goimports / gopls / dlv
# 不再装 golangci-lint（约 60MB，检查交给 gopls 的 staticcheck）
install_go_tools() {
  export PATH="/usr/local/go/bin:$PATH"
  if ! command -v go >/dev/null 2>&1; then
    warn "没有可用的 go，跳过 go 工具链"
    return 0
  fi
  local gobin=/usr/local/bin
  export GOBIN="$gobin"
  export GOPROXY="${GOPROXY:-https://goproxy.cn,direct}"
  for t in mvdan.cc/gofumpt@latest \
           golang.org/x/tools/cmd/goimports@latest \
           golang.org/x/tools/gopls@latest \
           github.com/go-delve/delve/cmd/dlv@latest; do
    local bin=${t%%@*}; bin=${bin##*/}
    if [[ -x "$gobin/$bin" ]]; then
      ok "$bin 已存在"
      continue
    fi
    if go install "$t"; then
      ok "$bin → $gobin/$bin"
    else
      warn "$bin 安装失败（可重跑本脚本续装）"
    fi
  done
}

install_npm_tools() {
  if ! command -v npm >/dev/null 2>&1; then warn "未找到 npm，跳过 Node LSP"; return; fi
  local pkgs=(basedpyright bash-language-server yaml-language-server
              vscode-langservers-extracted)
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
      | grep -o '"tag_name": *"v[^"]*"' | head -1 | sed 's/.*"v//;s/"//')" || true
    if [[ -n "$v" ]]; then
      tmp="$(mktemp -d)"
      if curl -fsSL --max-time 900 --retry 2 \
          "https://github.com/ryanoasis/nerd-fonts/releases/download/v${v}/JetBrainsMono.tar.xz" \
          -o "$tmp/f.tar.xz"; then
        tar -xJf "$tmp/f.tar.xz" -C "$dst" && n="$(ls -1 "$dst"/*.ttf 2>/dev/null | wc -l)" || true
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

# Neovim 本体：以前的脚本完全不管它，于是在"新机器 + 用户级 nvim"上，
# sudo 的 secure_path 看不到 nvim，步骤 5 静默失败，留下只有 lazy.nvim 的半成品共享库。
# 现在统一保证：/usr/local/bin/nvim 一定存在且 >=0.11，全文只用 $NVIM_BIN 调用。
nvim_wrapper() { # nvim_wrapper <真实 nvim 路径>：让 /usr/local/bin/nvim 对所有用户（含 root）可见
  local src="$1"
  if [[ "$src" == /usr/local/bin/nvim ]]; then NVIM_BIN=/usr/local/bin/nvim; return 0; fi
  case "$src" in
    /home/*) warn "nvim 在个人目录（$src），其他用户看不到；建议改成系统级安装" ;;
  esac
  cat > /usr/local/bin/nvim <<EOF
#!/bin/sh
exec "$src" "\$@"
EOF
  chmod 755 /usr/local/bin/nvim
  NVIM_BIN=/usr/local/bin/nvim
}

install_neovim() {
  local cand v found=""
  for cand in "$(command -v nvim 2>/dev/null || true)" /usr/local/bin/nvim /usr/bin/nvim; do
    [[ -n "$cand" && -x "$cand" ]] || continue
    v="$("$cand" --version 2>/dev/null | head -1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' || true)"
    if ver_ge "${v:-0}" 0.11; then
      ok "检测到 nvim $v（$cand）"
      case "$cand" in
        /home/*)
          # /home/* 通常是 750，其他用户根本进不去，软链/包装脚本都会 command not found。
          # 整份安装复制到 /opt 再暴露，避免"root 能用、别人不能用"。
          local srcroot newbin
          srcroot="$(cd "$(dirname "$cand")/.." && pwd)"
          rm -rf "/opt/$(basename "$srcroot")"
          if cp -a "$srcroot" /opt/ 2>/dev/null; then
            newbin="/opt/$(basename "$srcroot")/bin/nvim"
            if [[ -x "$newbin" ]]; then
              nvim_wrapper "$newbin"
              return 0
            fi
          fi
          warn "复制 $srcroot 到 /opt 失败，改为下载官方构建"
          break
          ;;
      esac
      nvim_wrapper "$cand"
      return 0
    fi
    [[ -z "$found" ]] && found="$cand（$v）"
  done
  [[ -n "$found" ]] && warn "已有 nvim $found 低于 0.11（配置用到 vim.uv / treesitter 主分支），改装新版"

  local tmp; tmp="$(mktemp -d)"
  if ! dl "https://github.com/neovim/neovim/releases/download/${NVIM_VER}/nvim-linux-x86_64.tar.gz" "$tmp/nvim.tar.gz" 600; then
    bad "neovim 下载失败，机器上没有可用 nvim，无法继续"
    rm -rf "$tmp"
    exit 1
  fi
  rm -rf /opt/nvim-linux-x86_64
  tar -xzf "$tmp/nvim.tar.gz" -C /opt
  rm -rf "$tmp"
  cat > /usr/local/bin/nvim <<'EOF'
#!/bin/sh
exec /opt/nvim-linux-x86_64/bin/nvim "$@"
EOF
  chmod 755 /usr/local/bin/nvim
  NVIM_BIN=/usr/local/bin/nvim
  ok "neovim $(/usr/local/bin/nvim --version | head -1 | awk '{print $2}') → /opt/nvim-linux-x86_64"
}

# tree-sitter CLI：nvim-treesitter 主分支靠 `tree-sitter build` 编译 parser。
# 缺它时语法仓库全部下载成功、parser 产物 0 个，而日志里只有一句 Installed 0/N。
install_ts_cli() {
  if have tree-sitter; then ok "tree-sitter CLI 已存在：$(tree-sitter --version)"; return; fi
  local tmp; tmp="$(mktemp -d)"
  if dl "https://github.com/tree-sitter/tree-sitter/releases/download/v${TS_CLI_VER}/tree-sitter-cli-linux-x64.zip" "$tmp/ts.zip" 600; then
    unzip -qo "$tmp/ts.zip" -d "$tmp"
    install -m 755 "$(find "$tmp" -maxdepth 2 -type f -name tree-sitter | head -1)" /usr/local/bin/tree-sitter
    ok "tree-sitter CLI $(/usr/local/bin/tree-sitter --version)"
  else
    warn "tree-sitter CLI 下载失败：parser 编译不出来，高亮会退化（不影响启动）"
  fi
  rm -rf "$tmp"
}

install_neovim
install_ts_cli
install_lua_ls
install_ruff
install_stylua
install_marksman
install_go
install_go_tools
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
# 7. nvim-classic 包装脚本
# -----------------------------------------------------------------------------
say "步骤 4/8  安装 nvim-classic 包装脚本"
# 目标路径在安装时解析成绝对路径：不再写死 /usr/local/bin/nvim（apt 装是 /usr/bin/nvim，
# 用户级装是 ~/.local/bin/nvim，写死就会 command not found）
cat > /usr/local/bin/nvim-classic <<EOF
#!/bin/sh
# 用旧的手写配置（/etc/xdg/nvim-classic）启动 Neovim
NVIM_APPNAME=nvim-classic exec ${NVIM_BIN:-/usr/local/bin/nvim} "\$@"
EOF
chmod 755 /usr/local/bin/nvim-classic
ok "/usr/local/bin/nvim-classic → ${NVIM_BIN:-/usr/local/bin/nvim}"

# -----------------------------------------------------------------------------
# 7.5 部署使用手册（/usr/local/share/doc/nvim-system）
#
# 手册放在这里而不是 /etc/xdg/nvim 里，原因是：
#   - /etc/xdg/nvim 是 Neovim 的 runtimepath 目录，塞 md 文件会被当作
#     runtime 文件扫描，没有必要；
#   - 用户平时用 less / cat 或 nvim 直接打开更方便，也能被 <leader>uH 命中。
# -----------------------------------------------------------------------------
say "步骤 5/8  部署使用手册 → $DOC_DIR"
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
# 8. 权限收敛：配置 root 所有 + 全局可读
#    插件库在用户自己家中，不归 root 管，这里不碰。
# -----------------------------------------------------------------------------
say "步骤 6/8  收紧权限"
chown -R root:root "$SYS_CONF" /opt/lua-language-server 2>/dev/null || true
[[ -d "$OLD_CONF" ]] && chown -R root:root "$OLD_CONF" 2>/dev/null || true
[[ -d /opt/marksman ]] && chown -R root:root /opt/marksman 2>/dev/null || true
chmod -R a+rX "$SYS_CONF"
[[ -d "$OLD_CONF" ]] && chmod -R a+rX "$OLD_CONF" || true
ok "配置 root:root + 全局可读；插件目录在各用户自己的 ~/.local/share/nvim 下"

# -----------------------------------------------------------------------------
# 9. 首启预热 + 冒烟测试：以普通用户身份真正跑一次
#
# 插件现在属于每个用户（~/.local/share/nvim/lazy），所以这里替他完成第一次启动：
#   :Lazy! restore → 按 lazy-lock.json 的锁定版本装齐（首次 5-15 分钟，视网络）
# 装完他第一次打开 nvim 就是热启动，不会看到满屏 "plugin not installed"。
# 失败直接 exit 1：留一个起不来的系统级配置没有意义。
# -----------------------------------------------------------------------------
say "步骤 7/8  首启预热 + 冒烟测试（首次约 5-15 分钟，视网络）"
PROBE_USER="$(awk -F: '$3>=1000 && $3<65534 && $7 !~ /nologin|false/ {print $1; exit}' /etc/passwd)"
UHOME=
PLUGINS=0
PARSERS=0

if [[ -z "$PROBE_USER" ]]; then
  warn "找不到可用的非 root 用户，跳过预热（插件会在各自首启时自行安装）"
else
  UHOME="$(getent passwd "$PROBE_USER" | cut -d: -f6)"
  [[ -n "$UHOME" ]] || UHOME="/home/$PROBE_USER"
  ok "探针用户：$PROBE_USER（$UHOME）"

  # 空的 XDG_CONFIG_HOME 用来挡住 ~/.config/nvim：否则探针用户若有个人配置，
  # 这里测的就是他那一份，系统级配置坏了也会"通过"。
  ISOLATE="$(mktemp -d)"; chmod 755 "$ISOLATE"

  # 镜像：给这次预热的 git 进程临时注入 insteadOf。只作用于本命令，
  # 不写 ~/.gitconfig 也不写系统配置，避免以后 push 也走第三方代理。
  git_env=()
  if [[ -n "$GITHUB_MIRROR" ]]; then
    git_env=(
      GIT_CONFIG_COUNT=1
      "GIT_CONFIG_KEY_0=url.${GITHUB_MIRROR%/}/https://github.com/.insteadOf"
      "GIT_CONFIG_VALUE_0=https://github.com/"
    )
    ok "预热走镜像 $GITHUB_MIRROR（仅本次命令，不改 git 配置）"
  fi

  timeout 1200 sudo -u "$PROBE_USER" env XDG_CONFIG_HOME="$ISOLATE" XDG_CONFIG_DIRS=/etc/xdg \
    GITHUB_MIRROR="$GITHUB_MIRROR" "${git_env[@]}" \
    "$NVIM_BIN" --headless "+Lazy! restore" +qa 2>&1 | tail -3 || true

  # 判断"装好了"的标准不是目录存在——clone 失败也会留下空壳目录，lazy 会当它已装。
  # 这里只认 .git/HEAD 有内容的目录，损坏的删掉重装，最多三轮。
  count_ok() {
    local n=0 d
    for d in "$UHOME/.local/share/nvim/lazy"/*/; do
      if [[ -s "${d%/}/.git/HEAD" ]]; then n=$((n + 1)); fi
    done
    printf '%s' "$n"
  }

  # 以锁文件为准判断"装齐"：锁里 55 条就得有 55 个能用的克隆，光看目录数会漏掉半截的
  EXPECT="$(grep -cE '^  "[^"]+": \{' "$SYS_CONF/lazy-lock.json" 2>/dev/null || true)"
  case "${EXPECT:-}" in ''|*[!0-9]*) EXPECT="$MIN_PLUGINS" ;; esac
  if (( EXPECT < MIN_PLUGINS )); then EXPECT="$MIN_PLUGINS"; fi
  ok "锁文件要求 $EXPECT 个插件"

  for round in 1 2 3; do
    PLUGINS="$(count_ok)"
    if (( PLUGINS >= EXPECT )); then break; fi
    warn "第 $round 轮补装：完整插件 $PLUGINS/$EXPECT"
    for d in "$UHOME/.local/share/nvim/lazy"/*/; do
      [[ -d "$d" && ! -s "${d%/}/.git/HEAD" ]] || continue
      rm -rf "${d%/}"; ok "清理未完成的插件目录：$(basename "$d")"
    done
    timeout 1200 sudo -u "$PROBE_USER" env XDG_CONFIG_HOME="$ISOLATE" XDG_CONFIG_DIRS=/etc/xdg \
      GITHUB_MIRROR="$GITHUB_MIRROR" "${git_env[@]}" \
      "$NVIM_BIN" --headless "+Lazy! install" +qa 2>&1 | tail -3 || true
    if (( round < 3 )); then sleep 20; fi
  done
  PLUGINS="$(count_ok)"
  PARSERS="$(find "$UHOME/.local/share/nvim/site/parser" -maxdepth 1 -name '*.so' 2>/dev/null | wc -l)" || true

  D="$(mktemp -d)"; chmod 755 "$D"
  printf 'local M = {}\nreturn M\n' > "$D/a.lua"
  cat > "$D/c.lua" <<LUA
local p = require("lazy.core.config").plugins
local n = 0; for _ in pairs(p) do n = n + 1 end
local ok = p["LazyVim"] ~= nil and p["flash.nvim"] ~= nil and p["which-key.nvim"] ~= nil and n >= ${EXPECT}
io.stdout:write((ok and "SMOKE PASS" or "SMOKE FAIL") .. " declared=" .. n .. "\n")
io.stdout:flush(); vim.cmd("qa!")
LUA
  chmod -R a+rX "$D"
  R="$(sudo -u "$PROBE_USER" env XDG_CONFIG_HOME="$ISOLATE" XDG_CONFIG_DIRS=/etc/xdg bash -lc "cd '$D' && timeout 120 ${NVIM_BIN} --headless a.lua -c 'luafile $D/c.lua' 2>&1" | grep -a SMOKE | head -1)"
  [[ "${R:0:10}" == "SMOKE PASS" ]] && ok "$PROBE_USER: $R" || warn "$PROBE_USER: ${R:-无输出}"
  rm -rf "$D" "$ISOLATE"
fi

# -----------------------------------------------------------------------------
# 10. 结果校验：硬指标不达标就 exit 1
# -----------------------------------------------------------------------------
say "步骤 8/8  结果校验"
FAIL=0
[[ -f "$SYS_CONF/init.lua" ]] || bad "$SYS_CONF/init.lua 未部署"
[[ -f "$SYS_CONF/lua/config/lazy.lua" ]] || bad "$SYS_CONF/lua/config/lazy.lua 未部署"
[[ -f "$SYS_CONF/lazy-lock.json" ]] || bad "$SYS_CONF/lazy-lock.json 未部署"
for b in nvim tree-sitter lua-language-server marksman ruff stylua; do have "$b" || bad "缺 $b"; done
# Go 链：装不上只提醒，不阻塞（配置本身没有它也能跑，只是没有补全/调试）
for b in go gopls dlv; do have "$b" || warn "缺 $b：Go 补全/调试不可用（可重跑脚本或手动装）"; done
[[ -x /usr/local/bin/nvim-classic ]] || bad "nvim-classic 未安装"
if [[ -n "$PROBE_USER" ]]; then
  (( PLUGINS >= EXPECT )) || bad "$PROBE_USER 的插件库不完整（$PLUGINS 个，需 ≥$EXPECT）"
  # 冒烟：真实用户 + 隔离的个人配置目录加载系统配置，declared 数够才算过
  [[ "${R:0:10}" == "SMOKE PASS" ]] || bad "$PROBE_USER 冒烟未通过：${R:-无输出}"
fi

# 硬门槛：不依赖插件，检查配置本身。不能用 root 直接启动来验证——root 没有插件，
# lazy 找不到 lazyvim.plugins，必然报 "No specs found"，那测的是"没装插件"而非"配置写错"。
LUA_N=0 LUA_BAD=0
while IFS= read -r f; do
  LUA_N=$((LUA_N + 1))
  if ! "$NVIM_BIN" --headless -u NONE \
      -c "lua local c,e=loadfile([[$f]]); if not c then io.stderr:write(tostring(e)..'\n'); vim.cmd('cq') end" \
      -c "qa!" >/dev/null 2>&1; then
    bad "Lua 语法错误：${f#"$SYS_CONF"/}"; LUA_BAD=$((LUA_BAD + 1))
  fi
done < <(find "$SYS_CONF" -type f -name '*.lua')
if (( LUA_BAD == 0 )); then ok "$LUA_N 个 Lua 配置文件语法通过"; fi

if "$NVIM_BIN" --headless -u NONE \
    -c "lua local ok,e=pcall(function() local h=assert(io.open('$SYS_CONF/lazy-lock.json')); local d=vim.json.decode(h:read('*a')); assert(type(d)=='table' and next(d)) end); if not ok then io.stderr:write(tostring(e)..'\n'); vim.cmd('cq') end" \
    -c "qa!" >/dev/null 2>&1; then
  ok "lazy-lock.json 可解析"
else
  bad "lazy-lock.json 不可解析"
fi

# 移植性：配置里不该有写死的家目录
if grep -rqE '/home/[A-Za-z0-9_]+|/Users/[A-Za-z0-9_]+' "$SYS_CONF/init.lua" "$SYS_CONF/lua" 2>/dev/null; then
  warn "配置里有写死的家目录：$(grep -rlE '/home/[A-Za-z0-9_]+|/Users/[A-Za-z0-9_]+' "$SYS_CONF/init.lua" "$SYS_CONF/lua" 2>/dev/null | head -3 | tr '\n' ' ')"
else
  ok "配置无写死的家目录"
fi

(( FAIL == 0 )) || { bad "校验未通过（$FAIL 项），退出码 1"; exit 1; }

say "安装完成 ✓"
cat <<EOF

  配置：$SYS_CONF（root 所有、只读，全用户共用同一份）
  插件：每个用户自己的 ~/.local/share/nvim/lazy（已为 ${PROBE_USER:-首个用户} 预装 $PLUGINS 个）
  parser：~/.local/share/nvim/site（首次打开对应文件时按需编译，当前 $PARSERS 个）

  使用方式：
    nvim             → LazyVim（系统默认配置）
    nvim-classic     → 旧的手写配置

  Go 工具链：/usr/local/go + gopls + dlv（供补全/调试；缺了看日志）
  升级插件（不需要 root，各用户各自升级自己的那份）：
    nvim  →  :Lazy update  →  :TSUpdate  →  :qa

  旧共享库若还在 /usr/local/share/nvim，可以删掉回收空间：
    sudo rm -rf /usr/local/share/nvim

  日志：$LOG
EOF
