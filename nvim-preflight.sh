#!/usr/bin/env bash
# =============================================================================
# nvim-config 安装前体检（只读，不装任何东西、不写任何文件）
#
#   用法：bash nvim-preflight.sh
#   退出码：0 = 没有阻塞项；1 = 存在阻塞项，别急着跑 install.sh
#
# 设计原则：只回答三个问题
#   1. 这台机器满足 install.sh 的硬前提吗？
#   2. 网络能拿到 GitHub 吗（含镜像备选）？
#   3. 现在机器上有没有"装了一半"的残留、会把配置整体搞崩？
# =============================================================================
set -uo pipefail

BLOCK=0; WARN=0
if [[ -t 1 ]]; then C_G=$'\033[32m'; C_Y=$'\033[33m'; C_R=$'\033[31m'; C_B=$'\033[36m'; C_0=$'\033[0m'
else C_G=; C_Y=; C_R=; C_B=; C_0=; fi

ok()   { printf '  %s✓%s %s\n' "$C_G" "$C_0" "$*"; }
warn() { printf '  %s!%s %s\n' "$C_Y" "$C_0" "$*"; WARN=$((WARN+1)); }
bad()  { printf '  %s✗%s %s\n' "$C_R" "$C_0" "$*"; BLOCK=$((BLOCK+1)); }
fix()  { printf '      %s→ %s%s\n' "$C_B" "$*" "$C_0"; }
head_() { printf '\n%s== %s ==%s\n' "$C_B" "$*" "$C_0"; }
have() { command -v "$1" >/dev/null 2>&1; }

ver_ge() { # ver_ge 0.11.6 0.11 → 首个参数是否 >= 第二个
  local a=${1//[!0-9.]/} b=${2//[!0-9.]/}
  [[ -z "$a" ]] && return 1
  IFS=. read -r -a A <<<"$a"; IFS=. read -r -a B <<<"$b"
  for i in 0 1 2; do
    local x=${A[i]:-0} y=${B[i]:-0}
    (( 10#$x > 10#$y )) && return 0
    (( 10#$x < 10#$y )) && return 1
  done
  return 0
}

# -----------------------------------------------------------------------------
head_ "1. 系统与硬件"
if [[ -r /etc/os-release ]]; then
  . /etc/os-release
  ok "发行版：${PRETTY_NAME:-$ID}"
  case " ${ID:-} ${ID_LIKE:-} " in
    *" debian "*|*" ubuntu "*) : ;;
    *) warn "非 Debian 系：install.sh 的 apt 段落会失败（仅影响 shfmt/shellcheck/wl-clipboard，可忽略）" ;;
  esac
else
  warn "读不到 /etc/os-release（非 Linux？本脚本只覆盖 Linux/WSL）"
fi
grep -qiE "microsoft|wsl" /proc/version 2>/dev/null && ok "运行在 WSL 内" || ok "非 WSL（脚本里的 WSL 专属逻辑不生效）"

case "$(uname -m)" in
  x86_64) ok "架构 x86_64（与脚本下载的预编译包匹配）" ;;
  *) bad "架构 $(uname -m)：install.sh 只下载 x86_64 的二进制" ;;
esac

FREE_MB=$(df -Pk /usr/local 2>/dev/null | awk 'NR==2{print int($4/1024)}')
if [[ -n "${FREE_MB:-}" ]]; then
  if (( FREE_MB >= 2048 )); then ok "/usr/local 可用 ${FREE_MB}MB（建议 ≥2GB）"
  else bad "/usr/local 仅剩 ${FREE_MB}MB，装插件+字体+LSP 大约要 1.5GB"; fi
fi

# -----------------------------------------------------------------------------
head_ "2. 权限"
if [[ $EUID -eq 0 ]]; then
  ok "当前是 root"
elif sudo -n true 2>/dev/null; then
  ok "非 root，但 sudo 免密可用"
else
  warn "非 root 且 sudo 不免密：install.sh 需要 root，会要求交互输密码"
  fix "显式执行：sudo bash install.sh"
fi

# -----------------------------------------------------------------------------
head_ "3. 必需命令"
for c in git curl tar unzip; do
  have "$c" && ok "$c" || { bad "缺少 $c"; fix "sudo apt-get install -y $c"; }
done
for c in make cc; do
  have "$c" && ok "$c（treesitter parser 编译需要）" || { bad "缺少 $c"; fix "sudo apt-get install -y build-essential"; }
done
have fc-cache && ok "fc-cache（Nerd Font 生效需要）" || { warn "缺少 fc-cache，字体装了也不生效"; fix "sudo apt-get install -y fontconfig"; }

# -----------------------------------------------------------------------------
head_ "4. Neovim 本体（缺了由 install.sh 自己装）"
if have nvim; then
  NVIM_V=$(nvim --version | head -1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+')
  if ver_ge "$NVIM_V" 0.11; then ok "nvim $NVIM_V（$(command -v nvim)）"
  else bad "nvim $NVIM_V 过旧，配置用到 vim.uv，且 treesitter 主分支要求 ≥0.11"; fix "升级到最新 release"; fi
  if command -v sudo >/dev/null 2>&1 && sudo -n true 2>/dev/null; then
    ROOT_NVIM=$(sudo -n sh -c 'command -v nvim' 2>/dev/null)
    if [[ -n "$ROOT_NVIM" ]]; then ok "root 的 PATH 里能看到 nvim（$ROOT_NVIM）"
    else
      bad "root 的 PATH 里看不到 nvim → install.sh 步骤 5 会失败，留下只有 lazy.nvim 的半成品共享库"
      fix "sudo env \"PATH=$(dirname "$(command -v nvim)"):\$PATH\" bash install.sh"
    fi
  else
    warn "无法自动验证 root 能否找到 nvim（sudo 需要密码）。这是 install.sh 最容易失败的一步，务必确认"
    fix "sudo env \"PATH=$(dirname "$(command -v nvim)"):\$PATH\" bash install.sh"
  fi
else
  warn "没有 nvim：install.sh 会自己装（下载 v0.13.0 到 /opt），无需手动准备"
  fix "先装本体（示例）：curl -L https://github.com/neovim/neovim/releases/latest/download/nvim-linux-x86_64.tar.gz | sudo tar xz -C /usr/local --strip-components=1"
fi

# -----------------------------------------------------------------------------
head_ "5. 工具链（缺了会有功能静默失效）"
have tree-sitter && ok "tree-sitter CLI $(tree-sitter --version 2>/dev/null | awk '{print $2}')" \
  || { bad "缺 tree-sitter CLI：nvim-treesitter 主分支用它编译，缺了只显示「Installed 0/N」而不报错"; fix "npm i -g tree-sitter-cli  或装官方 release 二进制"; }
have node && ok "node $(node -v)" || { warn "缺 node：basedpyright/bashls/yamlls 等 Node LSP 都装不了"; fix "用 nvm 或 NodeSource 装 Node 20+"; }
have npm  && { NPM_V=$(cd /tmp && npm -v 2>/dev/null); [[ -n "$NPM_V" ]] && ok "npm $NPM_V" || warn "npm 存在但执行异常（检查 ~/.npmrc）"; } || warn "缺 npm（同上）"
have go   && ok "go $(go version | awk '{print $3}')" || { warn "缺 go：gopls/dlv/gofumpt/goimports 都不会装，.go 文件没有补全与调试"; fix "重跑 install.sh 会自动装 Go 1.22+"; }
have python3 && ok "python3 $(python3 -V 2>&1 | awk '{print $2}')" || warn "缺 python3"
for c in wl-copy xsel xclip; do have "$c" && { ok "剪贴板 provider：$c"; break; }; done || warn "没有 wl-copy/xsel/xclip：WSL 下 unnamedplus 剪贴板会不可用"

# -----------------------------------------------------------------------------
head_ "6. 网络（GitHub 是主要瓶颈）"
probe() { # probe <url> <label>
  local out rc code time
  out=$(curl -sS -m 10 -o /dev/null -w '%{http_code} %{time_total}' "$1" 2>/dev/null); rc=$?
  if (( rc == 28 )); then warn "$2 超时（>10s）：能连但慢，clone 大仓库容易 early EOF"
  elif (( rc != 0 )); then bad "$2 不可达（curl exit $rc）"
  else
    code=${out%% *}; time=${out##* }
    local ms; ms=$(awk -v t="$time" 'BEGIN{printf "%d", t*1000}')
    if [[ "$code" == 2* || "$code" == 3* ]]; then
      (( ms > 3000 )) && warn "$2 通但慢（${ms}ms）" || ok "$2 ${ms}ms"
    else bad "$2 返回 HTTP $code"; fi
  fi
}
probe https://github.com "github.com"
probe https://codeload.github.com "codeload（tarball 走这里）"
probe https://raw.githubusercontent.com "raw.githubusercontent"
probe "https://ghfast.top/https://raw.githubusercontent.com/neovim/neovim/master/README.md" "镜像 ghfast.top"
[[ -n "${https_proxy:-${HTTPS_PROXY:-}}" ]] && ok "检测到代理：${https_proxy:-$HTTPS_PROXY}" || warn "无 https_proxy 环境变量（若上面偏慢，可考虑配代理或镜像）"

# -----------------------------------------------------------------------------
head_ "7. 现有状态（半成品 / 旧方案残留）"
# 新方案：配置系统级、插件每用户。旧共享库 /usr/local/share/nvim 只是残留，
# 不会被任何配置引用，但会白占空间、并让默认 rtp 带上残缺的 parser。
if [[ -d /usr/local/share/nvim ]]; then
  N=$(find /usr/local/share/nvim/lazy -maxdepth 1 -mindepth 1 -type d 2>/dev/null | wc -l)
  warn "旧共享库残留 /usr/local/share/nvim（插件 $N 个，$(du -sh /usr/local/share/nvim 2>/dev/null | cut -f1)）：新方案不用它，可删"
  fix "sudo rm -rf /usr/local/share/nvim   # 回收空间，不影响新配置"
fi
[[ -d /etc/xdg/nvim ]] && warn "/etc/xdg/nvim 已存在（上次装过），将被覆盖；旧配置会备份成 nvim-classic" || ok "/etc/xdg/nvim 干净"

if [[ -d "$HOME/.config/nvim" ]]; then
  if [[ -d "$HOME/.config/nvim/.git" ]]; then
    warn "个人配置 ~/.config/nvim（git 仓库）存在 → 它的优先级高于系统级，install.sh 装完也不会生效"
    fix "二选一：删掉个人 clone，或直接用这份个人配置（插件同样在 ~/.local/share/nvim）"
  else
    warn "$HOME/.config/nvim 已存在但不像 git 仓库，install.sh 会无视它继续装系统级"
  fi
else
  ok "$HOME/.config/nvim 不存在（系统级配置会直接生效）"
fi
if [[ -d "$HOME/.local/share/nvim/lazy" ]]; then
  ok "个人插件库已存在（$(find "$HOME/.local/share/nvim/lazy" -maxdepth 1 -mindepth 1 -type d | wc -l) 个），新方案会直接复用"
fi

# -----------------------------------------------------------------------------
head_ "8. LSP / 格式化工具（install.sh 之后该出现的）"
CORE="lua-language-server marksman ruff stylua basedpyright"
EXTRA="gopls dlv gofumpt goimports bash-language-server yaml-language-server vscode-json-language-server shfmt shellcheck"
MISS_CORE=(); for c in $CORE; do have "$c" || MISS_CORE+=("$c"); done
MISS_EXTRA=(); for c in $EXTRA; do have "$c" || MISS_EXTRA+=("$c"); done
[[ ${#MISS_CORE[@]} -eq 0 ]] && ok "核心 LSP 全在" || { warn "核心缺失：${MISS_CORE[*]}（打开对应文件就会报 spawn 失败）"; fix "这些由 install.sh 负责安装，装完再复查一次"; }
[[ ${#MISS_EXTRA[@]} -eq 0 ]] && ok "扩展工具全在" || warn "扩展缺失：${MISS_EXTRA[*]}"

# -----------------------------------------------------------------------------
head_ "结论"
SELF_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
if (( BLOCK == 0 )); then
  printf '  %s可以安装。%s' "$C_G" "$C_0"
  (( WARN > 0 )) && printf '（%d 个提醒，不影响主流程）\n' "$WARN" || printf '\n'
  if [[ -f "$SELF_DIR/install.sh" ]]; then
    printf '  下一步：sudo bash %s/install.sh\n' "$SELF_DIR"
  else
    printf '  下一步：把本脚本放进 nvim-config 仓库根目录再跑，然后 sudo bash <仓库>/install.sh\n'
  fi
  exit 0
else
  printf '  %s先别装：%d 个阻塞项%s' "$C_R" "$BLOCK" "$C_0"
  (( WARN > 0 )) && printf '，另有 %d 个提醒' "$WARN"
  printf '。按上面的 → 逐条处理后再跑。\n'
  exit 1
fi
