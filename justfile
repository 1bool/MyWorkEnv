# MyWorkEnv — task runner
#   just install   → idempotent, skips what's already there
#   just update    → upgrade everything
#   just <recipe>  → run a single step independently

set shell := ["bash", "-c"]

# GitHub 加速镜像前缀（国内直连慢/被墙）。
# 启动时自动探测最快可用的代理（30 分钟内复用缓存，见 scripts/proxy.sh）。
# 手工指定：GH_PROXY=<前缀>；锁定不探测：GH_PROXY_LOCK=1（空值=直连）。
gh_proxy := `bash scripts/proxy.sh detect`

default:
    @just --list --unsorted

# 探测并列出各 GitHub 代理的可用性与耗时
proxy:
    @bash scripts/proxy.sh list

# 打印本次运行选用的 GitHub 代理（update/install 的首个依赖）
[private]
proxy-info:
    @p="{{ gh_proxy }}"; echo "GitHub proxy: ${p:-<direct>}"; echo "  提示：下载/克隆类步骤可能耗时数分钟，带 ⏳ 或进度条的行表示正在工作，请勿中断"

install: proxy-info prep bootstrap packages msys2 dotfiles fonts plugins ai gitmux
    @echo "=== MyWorkEnv installed ==="

update: proxy-info bootstrap bootstrap-update dotfiles-update packages packages-update msys2 fonts-update plugins plugins-update ai ai-update gitmux-update
    @echo "=== MyWorkEnv updated ==="

# ── Prep: one-time system setup (passwordless sudo, WSL PATH fix) ──
prep:
    @echo "=== Prep ==="; \
    source scripts/detect.sh; \
    if is_msys2; then echo "  (MSYS2 — nothing to do)"; exit 0; fi; \
    command -v sudo >/dev/null 2>&1 || { echo "  ✗ sudo not found"; exit 1; }; \
    if [ -f "/etc/sudoers.d/nopass_for_$USER" ]; then echo "  ✓ passwordless sudo already set"; \
    else \
        echo "  → enabling passwordless sudo (enter password once)..."; \
        echo "$USER ALL=(ALL) NOPASSWD: ALL" | sudo tee "/etc/sudoers.d/nopass_for_$USER" >/dev/null && sudo chmod 0440 "/etc/sudoers.d/nopass_for_$USER" && echo "  ✓ passwordless sudo enabled"; \
    fi; \
    if is_wsl; then \
        echo "  ✓ WSL: appendWindowsPath 保持默认 (true)，Windows 命令（cmd.exe 等）可直调"; \
    fi

# ── Bootstrap ──
bootstrap:
	@echo "=== Bootstrap ==="; \
	source scripts/detect.sh; \
	if is_msys2; then \
	    if ! command -v unzip >/dev/null || ! command -v git >/dev/null || ! command -v curl >/dev/null; then setup_msys2_mirror; fi; \
	    command -v unzip >/dev/null || pacman -S --noconfirm unzip; \
	    command -v git   >/dev/null || pacman -S --noconfirm git; \
	    command -v curl  >/dev/null || pacman -S --noconfirm curl; \
	elif is_macos; then \
	    command -v unzip >/dev/null || brew install unzip; \
	    command -v git   >/dev/null || brew install git; \
	elif is_debian; then \
	    if ! command -v unzip >/dev/null || ! command -v git >/dev/null; then setup_debian_mirror; fi; \
	    command -v unzip >/dev/null || { sudo apt-get update && sudo apt-get -y install unzip; }; \
	    command -v git   >/dev/null || { sudo apt-get -y install git; }; \
	    command -v curl  >/dev/null || { sudo apt-get update && sudo apt-get -y install curl; }; \
	elif is_rhel; then \
	    command -v unzip >/dev/null || sudo dnf -y install unzip; \
	    command -v git   >/dev/null || sudo dnf -y install git; \
	    command -v curl  >/dev/null || sudo dnf -y install curl; \
	fi; \
	CHEZMOI_BIN="$HOME/.local/bin/chezmoi"; \
	if is_msys2; then \
	    W="$(cygpath -u "$USERPROFILE/.local/bin" 2>/dev/null || echo "$USERPROFILE/.local/bin")"; \
	    if { [ -x "$W/chezmoi.exe" ] || [ -x "$W/chezmoi" ]; } && [ ! -x "$CHEZMOI_BIN" ] && [ ! -x "$CHEZMOI_BIN.exe" ]; then \
	        mkdir -p "$HOME/.local/bin"; \
	        [ -x "$W/chezmoi.exe" ] && cp -f "$W/chezmoi.exe" "$HOME/.local/bin/chezmoi.exe"; \
	        [ -x "$W/chezmoi" ] && cp -f "$W/chezmoi" "$HOME/.local/bin/chezmoi"; \
	        chmod +x "$HOME/.local/bin/chezmoi"* 2>/dev/null || true; \
	        echo "  ✓ chezmoi 迁移到 ~/.local/bin"; \
	    fi; \
	    if { [ -e "$W/chezmoi.exe" ] || [ -e "$W/chezmoi" ]; } && \
	       { [ -x "$HOME/.local/bin/chezmoi.exe" ] || [ -x "$HOME/.local/bin/chezmoi" ]; }; then \
	        rm -f "$W/chezmoi.exe" "$W/chezmoi" 2>/dev/null || true; \
	    fi; \
	fi; \
	if command -v chezmoi >/dev/null 2>&1 || [ -x "$CHEZMOI_BIN" ] || [ -x "$CHEZMOI_BIN.exe" ]; then echo "  ✓ chezmoi"; \
	else \
	    if install_chezmoi; then echo "  ✓ chezmoi installed"; \
	    else echo "  ✗ chezmoi install failed (get.chezmoi.io / GH_PROXY unreachable)"; fi; \
	fi; \
	if is_msys2; then \
	    CONF="$(cygpath -u "${XDG_CONFIG_HOME:-$HOME/.config}" 2>/dev/null || echo "${XDG_CONFIG_HOME:-$HOME/.config}")"; \
	    C="$CONF/chezmoi/chezmoi.toml"; \
	    mkdir -p "$(dirname "$C")"; \
	    grep -q '\[interpreters' "$C" 2>/dev/null || \
	        printf '[data]\n  isWSL = false\n[interpreters.sh]\n  command = "bash"\n[interpreters.bash]\n  command = "bash"\n' > "$C"; \
	    if [ -e "$USERPROFILE/.config/chezmoi" ]; then \
	        rm -rf "$USERPROFILE/.config/chezmoi" 2>/dev/null; \
	        echo "  ✓ 移除 USERPROFILE 下的旧 chezmoi 配置"; \
	    fi; \
	fi

bootstrap-update:
    @echo "  chezmoi: checking..."; \
    source scripts/detect.sh; \
    if ! command -v chezmoi >/dev/null 2>&1; then echo "    ✗ chezmoi not found"; exit 0; fi; \
    CHEZMOI_ERR=""; \
    if CHEZMOI_ERR=$(chezmoi upgrade 2>&1); then echo "    ✓ upgraded"; \
    elif printf '%s' "$CHEZMOI_ERR" | grep -q "cannot determine upgrade method"; then \
        LATEST="$(github_latest_tag twpayne/chezmoi)"; \
        [ -n "$LATEST" ] || LATEST=$(chezmoi doctor 2>/dev/null | awk '$2=="latest-version"{print $3}'); \
        CURRENT=$(chezmoi --version 2>/dev/null | sed -n 's/.*version \(v[0-9.]*\).*/\1/p'); \
        if [ -n "$LATEST" ] && [ "v${LATEST#v}" = "v${CURRENT#v}" ]; then \
            echo "    ✓ up to date (v${LATEST#v})"; exit 0; \
        fi; \
        echo "    (手动安装的二进制无法自升级，重装 ${LATEST:-最新版})..."; \
        if install_chezmoi; then echo "    ✓ reinstalled latest"; \
        else echo "    ✗ chezmoi reinstall failed (get.chezmoi.io / GH_PROXY unreachable)"; fi; \
    else \
        printf '%s\n' "$CHEZMOI_ERR" | sed 's/^/    /'; \
        echo "    ✓ up to date"; \
    fi

# ── System packages ──
packages:
    @echo "=== Packages ==="; \
    source scripts/detect.sh; \
    if is_msys2; then \
        pacman -Syu --noconfirm; \
        pacman -S --noconfirm --needed $(grep -v '^#' packages/base.txt) $(grep -v '^#' packages/cygwin-msys.txt) || { echo "  ✗ pacman install failed — some packages missing"; exit 1; }; \
        if [ -n "${MINGW_PACKAGE_PREFIX:-}" ]; then \
            MINGW=""; \
            for pkg in $(grep -v '^#' packages/cygwin-mingw.txt); do \
                MINGW="$MINGW ${MINGW_PACKAGE_PREFIX}-$pkg"; \
            done; \
            [ -n "$MINGW" ] && pacman -S --noconfirm --needed -- $MINGW; \
        else \
            echo "  (MSYS — no MINGW_PACKAGE_PREFIX, skipping mingw packages)"; \
        fi; \
    elif is_macos; then \
        if ! command -v brew >/dev/null 2>&1; then \
            brew_script=""; \
            for u in "{{ gh_proxy }}https://raw.githubusercontent.com/Homebrew/install/master/install.sh" "https://raw.githubusercontent.com/Homebrew/install/master/install.sh"; do \
                brew_script="$(curl -fsSL --connect-timeout 10 --max-time 60 "$u" 2>/dev/null)" && [ -n "$brew_script" ] && break; \
            done; \
            if [ -n "$brew_script" ]; then NONINTERACTIVE=1 /bin/bash -c "$brew_script"; \
            else echo "  ✗ Homebrew install script download failed"; exit 1; fi; \
        fi; \
        brew install $(grep -h -v '^#' packages/base.txt packages/macos.txt) || { echo "  ✗ brew install failed — some packages missing"; exit 1; }; \
        pip config get global.index-url 2>/dev/null | grep -q tuna.tsinghua || pip config set global.index-url https://pypi.tuna.tsinghua.edu.cn/simple 2>/dev/null || true; \
        [ -f packages/pip.txt ] && for pkg in $(grep -v '^#' packages/pip.txt); do \
            command -v "$pkg" >/dev/null 2>&1 && continue; \
            if pip install --user --break-system-packages "$pkg"; then echo "    ✓ pip $pkg"; else echo "    ✗ pip $pkg failed"; fi; \
        done; \
    elif is_debian; then \
        sudo apt-get update; \
        sudo apt-get -y install $(grep -h -v '^#' packages/base.txt packages/debian.txt) || { echo "  ✗ apt install failed — some packages missing"; exit 1; }; \
        pip config get global.index-url 2>/dev/null | grep -q tuna.tsinghua || pip config set global.index-url https://pypi.tuna.tsinghua.edu.cn/simple 2>/dev/null || true; \
        [ -f packages/pip.txt ] && for pkg in $(grep -v '^#' packages/pip.txt); do \
            command -v "$pkg" >/dev/null 2>&1 && continue; \
            if pip install --user --break-system-packages "$pkg"; then echo "    ✓ pip $pkg"; else echo "    ✗ pip $pkg failed"; fi; \
        done; \
    elif is_rhel; then \
        sudo dnf -y install $(grep -h -v '^#' packages/base.txt packages/fedora.txt) || { echo "  ✗ dnf install failed — some packages missing"; exit 1; }; \
    fi

packages-update:
    @echo "=== Update packages ==="; \
    source scripts/detect.sh; \
    if is_msys2;   then pacman -Syu --noconfirm; \
    elif is_macos;  then brew update && brew upgrade; \
    elif is_debian; then sudo apt-get update && sudo apt-get -y upgrade; \
    elif is_rhel;   then sudo dnf -y upgrade; \
    fi

# ── MSYS2 system config ──
msys2:
    @echo "=== MSYS2 config ==="; \
    source scripts/detect.sh; \
    is_msys2 || { echo "Not MSYS2, skipping."; exit 0; }; \
    grep -q '/usr/bin/zsh' /etc/passwd 2>/dev/null || { \
        mkpasswd -c 2>/dev/null | sed 's|/usr/bin/bash|/usr/bin/zsh|' > /etc/passwd 2>/dev/null || \
        echo "$(whoami):*:$(id -u):$(id -g):$(id -un):/home/$(whoami):/usr/bin/zsh" > /etc/passwd; \
        echo "  ✓ passwd → zsh"; }; \
    grep -q 'LOGINSHELL=zsh' /msys2_shell.cmd 2>/dev/null || { \
        sed -i 's|set "LOGINSHELL=bash"|set "LOGINSHELL=zsh"|' /msys2_shell.cmd 2>/dev/null; \
        echo "  ✓ msys2_shell.cmd"; }; \
    mkdir -p ~/.local/bin; \
    for s in home/dot_local/bin/*; do \
        [ -f "$s" ] || continue; \
        [ -L ~/.local/bin/$(basename "$s") ] && continue; \
        ln -sf "$(pwd)/$s" ~/.local/bin/ 2>/dev/null && echo "  ✓ $(basename "$s")"; \
    done

# ── Dotfiles ──
dotfiles:
    @echo "=== Dotfiles ==="; \
    source scripts/detect.sh; \
    SRC="$(cygpath -m "$(pwd)" 2>/dev/null || echo "$(pwd)")"; \
    CONF="${XDG_CONFIG_HOME:-$(cygpath -m "$HOME/.config" 2>/dev/null || echo "$HOME/.config")}"; \
    mkdir -p "$CONF/chezmoi"; \
    if is_wsl; then WSL=true; else WSL=false; fi; \
    printf 'sourceDir = "%s/home"\n[data]\n  isWSL = %s\n[interpreters.sh]\n  command = "bash"\n[interpreters.bash]\n  command = "bash"\n' "$SRC" "$WSL" > "$CONF/chezmoi/chezmoi.toml"; \
    chezmoi apply --interactive=false; \
    if is_msys2; then bash scripts/win-env.sh; fi

dotfiles-update:
    @echo "=== Update dotfiles ==="; \
    source scripts/detect.sh; \
    if [ -n "$(git status --porcelain)" ]; then \
        echo "  (工作区有未提交改动，跳过 git pull)"; \
    else \
        if [ -n "{{ gh_proxy }}" ]; then \
            export GIT_CONFIG_COUNT=3; \
            export GIT_CONFIG_KEY_0="url.{{ gh_proxy }}https://github.com/.insteadOf"; \
            export GIT_CONFIG_VALUE_0="https://github.com/"; \
            export GIT_CONFIG_KEY_1="url.{{ gh_proxy }}https://github.com/.insteadOf"; \
            export GIT_CONFIG_VALUE_1="git@github.com:"; \
            export GIT_CONFIG_KEY_2="url.{{ gh_proxy }}https://github.com/.insteadOf"; \
            export GIT_CONFIG_VALUE_2="ssh://git@github.com/"; \
        fi; \
        ok=0; for i in 1 2 3; do \
            if git pull --ff-only; then ok=1; break; fi; \
            echo "  git pull 第 $i 次失败，3s 后重试..."; sleep 3; \
        done; \
        if [ "$ok" != 1 ] && [ -n "{{ gh_proxy }}" ]; then \
            echo "  (代理拉取失败，改用直连重试)"; \
            unset GIT_CONFIG_COUNT GIT_CONFIG_KEY_0 GIT_CONFIG_VALUE_0 GIT_CONFIG_KEY_1 GIT_CONFIG_VALUE_1 GIT_CONFIG_KEY_2 GIT_CONFIG_VALUE_2; \
            git pull --ff-only && ok=1 || true; \
        fi; \
        [ "$ok" = 1 ] || echo "  (git pull failed after 3 tries — network/SSH)"; \
    fi; \
    chezmoi apply --interactive=false

# ── Nerd Fonts (download + install) ──
fonts:
    @echo "=== Nerd Fonts ==="; \
    source scripts/detect.sh; \
    if is_wsl; then echo "WSL uses host fonts, skipping."; exit 0; fi; \
    FONTS="$(grep -v '^#' packages/fonts.txt 2>/dev/null | grep -v '^$' || true)"; \
    [ -n "$FONTS" ] || { echo "No fonts in packages/fonts.txt"; exit 0; }; \
    B="{{ gh_proxy }}https://github.com/ryanoasis/nerd-fonts/releases/latest/download"; \
    echo "  source: {{ gh_proxy }}github.com/ryanoasis/nerd-fonts"; \
    V=""; \
    for u in "https://api.github.com/repos/ryanoasis/nerd-fonts/releases/latest" "{{ gh_proxy }}https://api.github.com/repos/ryanoasis/nerd-fonts/releases/latest"; do \
        V=$(curl -s --connect-timeout 8 --max-time 15 "$u" | sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1); \
        [ -n "$V" ] && break; \
    done; \
    [ -n "$V" ] && echo "  latest: $V"; \
    if is_msys2; then MARKER="$USERPROFILE/fonts/NerdFonts/.version"; else MARKER="${XDG_DATA_HOME:-$HOME/.local/share}/fonts/NerdFonts/.version"; fi; \
    if is_msys2; then \
        D="$USERPROFILE/fonts/NerdFonts"; mkdir -p "$D"; \
        for f in $FONTS; do \
            if [ "${FONTS_FORCE:-}" != "1" ] && [ -n "$(find "$D/$f" -type f \( -name '*.ttf' -o -name '*.otf' \) 2>/dev/null | head -n 1)" ]; then echo "  ✓ $f (installed)"; continue; fi; \
            echo "  → $f ..."; \
            T=$(mktemp -d); \
            curl -C - -fL --progress-bar --http1.1 --connect-timeout 30 --speed-limit 1024 --speed-time 60 --retry 3 "$B/$f.zip" -o "$T/$f.zip" || { echo "  ✗ download"; rm -rf "$T"; continue; }; \
            rm -rf "$D/$f" 2>/dev/null; mkdir -p "$D/$f"; unzip -qo "$T/$f.zip" -d "$D/$f" 2>/dev/null || { echo "  ✗ unzip"; rm -rf "$T"; continue; }; \
            rm -rf "$T"; \
        done; \
        count=$(ls -d "$D"/*/ 2>/dev/null | wc -l); \
        echo "  $count families in $D"; \
        powershell -ExecutionPolicy Bypass -File "$(pwd)/scripts/install-fonts.ps1"; \
    else \
        T=$(mktemp -d); \
        for f in $FONTS; do \
            echo "  → $f ..."; \
            if is_macos; then [ "${FONTS_FORCE:-}" != "1" ] && ls /Library/Fonts/$f-Regular.ttf >/dev/null 2>&1 && { echo "✓"; continue; }; \
            elif is_linux; then [ "${FONTS_FORCE:-}" != "1" ] && [ -n "$(find "${XDG_DATA_HOME:-$HOME/.local/share}/fonts/NerdFonts/$f" -type f -name '*.ttf' 2>/dev/null | head -n 1)" ] && { echo "✓"; continue; }; \
            fi; \
            curl -C - -fL --progress-bar --http1.1 --connect-timeout 30 --speed-limit 1024 --speed-time 60 --retry 3 "$B/$f.zip" -o "$T/$f.zip" || { echo "download ✗"; continue; }; \
            unzip -qo "$T/$f.zip" -d "$T/$f" 2>/dev/null || { echo "unzip ✗"; continue; }; \
            added=0; skipped=0; \
            for ttf in "$T"/$f/*.ttf "$T"/$f/*/*.ttf; do \
                [ -f "$ttf" ] || continue; \
                fn=$(basename "$ttf"); \
                if is_macos; then \
                    [ -f "/Library/Fonts/$fn" ] && { skipped=$((skipped+1)); continue; }; \
                    cp "$ttf" /Library/Fonts/ 2>/dev/null && added=$((added+1)); \
                else \
                    D="${XDG_DATA_HOME:-$HOME/.local/share}/fonts/NerdFonts/$f"; \
                    [ -f "$D/$fn" ] && { skipped=$((skipped+1)); continue; }; \
                    mkdir -p "$D"; cp "$ttf" "$D/" 2>/dev/null && added=$((added+1)); \
                fi; \
            done; \
            echo "+$added$( [ $skipped -gt 0 ] && echo " (${skipped} skipped)" )"; \
        done; \
        rm -rf "$T"; \
        is_linux && fc-cache -fv 2>/dev/null || true; \
    fi; \
    [ -n "$V" ] && { mkdir -p "$(dirname "$MARKER")"; printf '%s\n' "$V" > "$MARKER"; }; \
    echo "  ✓ fonts"

# ── Fonts update (version-aware) ──
fonts-update:
    @echo "=== Fonts update ==="; \
    source scripts/detect.sh; \
    if is_wsl; then echo "WSL uses host fonts, skipping."; exit 0; fi; \
    if is_msys2; then MARKER="$USERPROFILE/fonts/NerdFonts/.version"; else MARKER="${XDG_DATA_HOME:-$HOME/.local/share}/fonts/NerdFonts/.version"; fi; \
    LATEST=""; \
    for u in "https://api.github.com/repos/ryanoasis/nerd-fonts/releases/latest" "{{ gh_proxy }}https://api.github.com/repos/ryanoasis/nerd-fonts/releases/latest"; do \
        LATEST=$(curl -s --connect-timeout 8 --max-time 15 "$u" | sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1); \
        [ -n "$LATEST" ] && break; \
    done; \
    INSTALLED="$(cat "$MARKER" 2>/dev/null || true)"; \
    FORCE=""; \
    if [ -n "$LATEST" ] && [ -n "$INSTALLED" ] && [ "$LATEST" != "$INSTALLED" ]; then \
        echo "  upgrade: $INSTALLED → $LATEST"; FORCE=1; \
    elif [ -z "$LATEST" ]; then \
        echo "  (version check failed — installing missing only)"; \
    else \
        echo "  ✓ up to date ($LATEST)"; \
    fi; \
    FONTS_FORCE="$FORCE" just fonts

# ── Clean（清理遗留包 + 字体/vim/tmux/nvim 孤儿 + opencode 路径迁移） ──
# 旧版放在 HOME 的仓库副本仅在 detect.sh/base.txt 同时存在时才删除，避免误删用户目录。
clean:
    @echo "=== Clean ==="; \
    source scripts/detect.sh; \
    if is_msys2; then \
        echo "Removing legacy packages..."; \
        for pkg in powerline-go the_silver_searcher perl-ack pylint exuberant-ctags; do \
            pacman -Q "$pkg" >/dev/null 2>&1 && { pacman -R --noconfirm "$pkg" 2>/dev/null; echo "  ✓ removed $pkg"; }; \
        done; \
        echo "Removing MSYS python + powerline-status (legacy)..."; \
        command -v pip >/dev/null 2>&1 && pip uninstall -y powerline-status 2>/dev/null || true; \
        for pkg in python python-pip python-setuptools; do \
            pacman -Q "$pkg" >/dev/null 2>&1 && { pacman -Rns --noconfirm "$pkg" 2>/dev/null && echo "  ✓ removed $pkg"; }; \
        done; \
        echo "Cleaning stale dotfiles..."; \
        rm -f ~/.dircolors ~/.fonts_installed 2>/dev/null; \
        echo "Cleaning orphan fonts..."; \
        powershell -ExecutionPolicy Bypass -Command '$keep=@(Get-Content packages/fonts.txt | Where-Object {$_ -notmatch "^#" -and $_.Trim() -ne ""} | ForEach-Object {$_.Trim()}); $store=Join-Path $env:USERPROFILE "fonts\NerdFonts"; $willInstall=@{}; foreach($f in $keep){$fd=Join-Path $store $f; if(Test-Path $fd){Get-ChildItem $fd -Filter *.ttf -ea 0 | ForEach-Object {$willInstall[$_.Name]=$true}; Get-ChildItem $fd -Filter *.otf -ea 0 | ForEach-Object {$willInstall[$_.Name]=$true}}}; $d=Join-Path $env:LOCALAPPDATA "Microsoft\Windows\Fonts"; Get-ChildItem $d -Filter "*NerdFont*" -ea 0 | Where-Object {-not $willInstall.ContainsKey($_.Name)} | ForEach-Object {Remove-Item $_.FullName -Force; Write-Host "  del file: $($_.Name)"}; $reg="HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Fonts"; $item=Get-Item $reg -ea 0; if($item){foreach($pn in $item.Property){$val=$item.GetValue($pn); if($val -like "*NerdFont*"){$fn=Split-Path $val -Leaf; if(-not $willInstall.ContainsKey($fn)){Remove-ItemProperty $reg -Name $pn -Force -ea 0; Write-Host "  del reg: $pn"}}}}; Write-Host "  ✓ orphan fonts + registry"'; \
        echo "  ✓ cleaned"; \
        echo "Removing old chezmoi state..."; \
        rm -rf "${USERPROFILE}/.config/chezmoi" 2>/dev/null; \
    elif is_macos; then \
        echo "Removing legacy packages..."; \
        brew uninstall the_silver_searcher powerline-go 2>/dev/null || true; \
        rm -f ~/.dircolors; \
    elif is_linux || is_wsl; then \
        echo "Removing legacy packages..."; \
        is_debian && { sudo apt-get -y remove exuberant-ctags silversearcher-ag powerline-go vim-scripts vim-addon-manager vim-airline vim-airline-themes python3-autopep8 2>/dev/null || true; }; \
        is_rhel && { sudo dnf -y remove ctags the_silver_searcher 2>/dev/null || true; }; \
        rm -f ~/.dircolors; \
    fi; \
    rm -rf fonts LS_COLORS dotfiles snippets 2>/dev/null; \
    for d in ~/.vim/plugged/*/; do \
        [ -d "$d" ] || continue; \
        dn=$(basename "$d"); keep=0; \
        for p in $(sed -n "s/.*'as': *'\([^']*\)'.*/\1/p; t end; s|^Plug '[^']*/\([^']*\)'.*|\1|p; :end" "$(pwd)/home/dot_vim/plugrc.vim"); do \
            [ "$dn" = "$p" ] && { keep=1; break; }; \
        done; \
        [ "$keep" -eq 0 ] && rm -rf "$d" && echo "  del: $dn/"; \
    done; \
    rm -rf ~/.vim/bundle 2>/dev/null; \
    rm -f ~/.vim/plugin/ctrlp.vim ~/.vim/plugin/lastplace.vim ~/.vim/plugin/youcompleteme.vim 2>/dev/null; \
    FDIR="${XDG_DATA_HOME:-$HOME/.local/share}/fonts/NerdFonts"; \
    if [ -d "$FDIR" ]; then \
        rm -f "$FDIR"/*.ttf "$FDIR"/*.otf 2>/dev/null; \
        if [ -f packages/fonts.txt ]; then \
            for d in "$FDIR"/*/; do \
                [ -d "$d" ] || continue; \
                dn=$(basename "$d"); keep=0; \
                for f in $(grep -v '^#' packages/fonts.txt | grep -v '^$'); do \
                    [ "$dn" = "$f" ] && { keep=1; break; }; \
                done; \
                [ "$keep" -eq 0 ] && rm -rf "$d" && echo "  del: $dn/"; \
            done; \
        fi; \
        fc-cache -fv "$FDIR" 2>/dev/null || true; \
    fi; \
    rm -f ~/.config/chezmoi/chezmoi.yaml ~/.config/chezmoi/chezmoi.json 2>/dev/null; \
    if [ -f ~/scripts/detect.sh ] && [ -f ~/packages/base.txt ]; then \
        rm -f ~/README.md ~/install.sh ~/justfile 2>/dev/null; \
        rm -rf ~/packages ~/scripts ~/bin ~/vim 2>/dev/null; \
        echo "  ✓ removed legacy repo copy in HOME"; \
    fi; \
    rm -f ~/.config/chezmoi/chezmoistate.boltdb 2>/dev/null; \
    if [ -x ~/.tmux/plugins/tpm/bin/clean_plugins ]; then \
        export TMUX_PLUGIN_MANAGER_PATH="${TMUX_PLUGIN_MANAGER_PATH:-$HOME/.tmux/plugins/}"; \
        tmux start-server 2>/dev/null || true; \
        tmux set-environment -g TMUX_PLUGIN_MANAGER_PATH "$TMUX_PLUGIN_MANAGER_PATH" 2>/dev/null || true; \
        ~/.tmux/plugins/tpm/bin/clean_plugins || true; \
    fi; \
    command -v nvim >/dev/null 2>&1 && nvim --headless "+Lazy! clean" +qa 2>&1 || true; \
    OC_NEW="$HOME/.opencode/bin"; OC_OLD="$HOME/.local/bin"; \
    ver_ge() { awk -v a="$1" -v b="$2" 'BEGIN{split(a,x,".");split(b,y,".");for(i=1;i<=3;i++){if((x[i]+0)>(y[i]+0))exit 0;if((x[i]+0)<(y[i]+0))exit 1}exit 0}'; }; \
    v_new=""; \
    for f in opencode.exe opencode; do \
        [ -z "$v_new" ] && [ -x "$OC_NEW/$f" ] && v_new="$("$OC_NEW/$f" --version 2>/dev/null | head -1)"; \
    done; \
    v_old=""; \
    for f in opencode.exe opencode; do \
        [ -z "$v_old" ] && [ -x "$OC_OLD/$f" ] && v_old="$("$OC_OLD/$f" --version 2>/dev/null | head -1)"; \
    done; \
    if [ -n "$v_old" ]; then \
        if [ -z "$v_new" ] || ver_ge "$v_old" "$v_new"; then \
            mkdir -p "$OC_NEW"; \
            for f in opencode opencode.exe; do \
                [ -f "$OC_OLD/$f" ] && cp -f "$OC_OLD/$f" "$OC_NEW/$f"; \
            done; \
            echo "  ✓ opencode $v_old → $OC_NEW"; \
        fi; \
        for f in opencode opencode.exe; do rm -f "$OC_OLD/$f" 2>/dev/null || true; done; \
        if [ -e "$OC_OLD/opencode.exe" ] || [ -e "$OC_OLD/opencode" ]; then \
            echo "  ! 旧 opencode 仍被占用，退出当前进程后重跑 clean 清理"; \
        fi; \
    fi; \
    if is_msys2; then \
        W="$(cygpath -u "$USERPROFILE/.local/bin" 2>/dev/null || echo "$USERPROFILE/.local/bin")"; \
        if [ -e "$W/opencode.exe" ] || [ -e "$W/opencode" ]; then \
            for f in opencode opencode.exe; do rm -f "$W/$f" 2>/dev/null || true; done; \
            echo "  ✓ 清理 USERPROFILE 下的旧 opencode"; \
        fi; \
        W="$(cygpath -u "$USERPROFILE/.local/bin" 2>/dev/null || echo "$USERPROFILE/.local/bin")"; \
        if { [ -e "$W/chezmoi.exe" ] || [ -e "$W/chezmoi" ]; } && { [ -x "$HOME/.local/bin/chezmoi.exe" ] || [ -x "$HOME/.local/bin/chezmoi" ]; }; then \
            rm -f "$W/chezmoi.exe" "$W/chezmoi" 2>/dev/null || true; \
            echo "  ✓ 清理 USERPROFILE 下的旧 chezmoi"; \
        fi; \
        if { [ -e "$W/claude.exe" ] || [ -e "$W/claude" ]; } && { [ -x "$HOME/.local/bin/claude.exe" ] || [ -x "$HOME/.local/bin/claude" ]; }; then \
            rm -f "$W/claude.exe" "$W/claude" 2>/dev/null || true; \
            if [ -e "$W/claude.exe" ] || [ -e "$W/claude" ]; then \
                echo "  ! 旧 claude 仍被占用，退出 claude 后重跑 clean"; \
            else \
                echo "  ✓ 清理 USERPROFILE 下的旧 claude"; \
            fi; \
        fi; \
        if [ -e "$W/win32yank.exe" ]; then \
            mkdir -p "$HOME/.local/bin"; \
            if [ -x "$HOME/.local/bin/win32yank.exe" ]; then \
                rm -f "$W/win32yank.exe" 2>/dev/null || true; \
                echo "  ✓ 清理 USERPROFILE 下的旧 win32yank"; \
            else \
                cp -f "$W/win32yank.exe" "$HOME/.local/bin/" && rm -f "$W/win32yank.exe" 2>/dev/null || true; \
                chmod +x "$HOME/.local/bin/win32yank.exe" 2>/dev/null || true; \
                echo "  ✓ win32yank 迁移到 ~/.local/bin"; \
            fi; \
        fi; \
    fi; \
    echo "=== Clean complete ==="
plugins:
    @echo "=== Plugins ==="; \
    source scripts/detect.sh; \
    if [ -n "{{ gh_proxy }}" ]; then \
        export GIT_CONFIG_COUNT=4; \
        export GIT_CONFIG_KEY_0="url.{{ gh_proxy }}https://github.com/.insteadOf"; \
        export GIT_CONFIG_VALUE_0="https://github.com/"; \
        export GIT_CONFIG_KEY_1="url.{{ gh_proxy }}https://github.com/.insteadOf"; \
        export GIT_CONFIG_VALUE_1="git@github.com:"; \
        export GIT_CONFIG_KEY_2="url.{{ gh_proxy }}https://github.com/.insteadOf"; \
        export GIT_CONFIG_VALUE_2="ssh://git@github.com/"; \
        export GIT_CONFIG_KEY_3="url.{{ gh_proxy }}https://github.com/.insteadOf"; \
        export GIT_CONFIG_VALUE_3="https://git::@github.com/"; \
    fi; \
    if [ -f ~/.vim/autoload/plug.vim ]; then echo "  ✓ vim-plug"; \
    else ok=0; for u in "{{ gh_proxy }}https://raw.githubusercontent.com/junegunn/vim-plug/master/plug.vim" "https://raw.githubusercontent.com/junegunn/vim-plug/master/plug.vim"; do \
        curl -fLo ~/.vim/autoload/plug.vim --create-dirs "$u" 2>/dev/null && { ok=1; break; }; \
    done; [ "$ok" = 1 ] && echo "  ✓ vim-plug" || echo "  ✗ vim-plug download failed"; fi; \
    mkdir -p ~/.vim; cp -f "$(pwd)/home/dot_vim/plugrc.vim" ~/.vim/pluginrc.vim 2>/dev/null && echo "  ✓ pluginrc" || echo "  ✗ pluginrc"; \
    command -v vim >/dev/null 2>&1 && { mkdir -p ~/.vim/plugged; missing=""; for p in $(sed -n "s/.*'as': *'\([^']*\)'.*/\1/p; t end; s|^Plug '[^']*/\([^']*\)'.*|\1|p; :end" "$(pwd)/home/dot_vim/plugrc.vim"); do [ -d "$HOME/.vim/plugged/$p" ] || missing="$missing $p"; done; if [ -n "$missing" ]; then echo "  installing missing vim plugins (git):$missing"; vim +PlugInstall +qall; else echo "  ✓ vim plugins"; fi; }; \
    if [ -d ~/.tmux/plugins/tpm ]; then echo "  ✓ tpm"; \
    else git clone --depth 1 https://github.com/tmux-plugins/tpm ~/.tmux/plugins/tpm && echo "  ✓ tpm" || echo "  ✗ tpm"; fi; \
    if [ -d ~/.tmux/plugins-manual/catppuccin ]; then echo "  ✓ catppuccin"; \
    else git clone --depth 1 https://github.com/catppuccin/tmux ~/.tmux/plugins-manual/catppuccin && echo "  ✓ catppuccin" || echo "  ✗ catppuccin"; fi; \
    if [ -f ~/.tmux.conf ] && [ -x ~/.tmux/plugins/tpm/bin/install_plugins ]; then \
        bash scripts/progress.sh note "安装 tmux 插件（tpm，依赖网络）"; \
        export TMUX_PLUGIN_MANAGER_PATH="${TMUX_PLUGIN_MANAGER_PATH:-$HOME/.tmux/plugins/}"; \
        tmux start-server 2>/dev/null || true; \
        tmux set-environment -g TMUX_PLUGIN_MANAGER_PATH "$TMUX_PLUGIN_MANAGER_PATH" 2>/dev/null || true; \
        ~/.tmux/plugins/tpm/bin/install_plugins && echo "  ✓ tmux plugins" || echo "  ✗ tmux plugins"; \
    fi; \
    command -v win32yank >/dev/null 2>&1 || { \
        uname -s | grep -qiE 'mingw|msys|cygwin' && { \
            echo "  installing win32yank (nvim clipboard)..."; \
            mkdir -p "$HOME/.local/bin"; T=$(mktemp -d); \
            curl -fL --connect-timeout 30 "{{ gh_proxy }}https://github.com/equalsraf/win32yank/releases/latest/download/win32yank-x64.zip" -o "$T/w.zip" && \
            unzip -qo "$T/w.zip" -d "$T" && cp -f "$T/win32yank.exe" "$HOME/.local/bin/" && chmod +x "$HOME/.local/bin/win32yank.exe" && echo "  ✓ win32yank" || echo "  ✗ win32yank download failed"; \
            rm -rf "$T"; \
        }; }; \
    stash_dirty_nvim_plugins; \
    command -v nvim >/dev/null 2>&1 && { echo "  installing nvim plugins (git)..."; if bash scripts/progress.sh run "同步 nvim 插件（git clone/pull）" nvim --headless "+Lazy! sync" +qa; then echo "  ✓ nvim plugins"; else echo "  ✗ nvim plugins sync failed"; fi; }; \
    if [ -x "$HOME/.local/bin/lua-ls/bin/lua-language-server" ]; then echo "  ✓ lua-language-server"; \
    else if source scripts/detect.sh && install_lua_ls; then echo "  ✓ lua-language-server"; else echo "  ✗ lua-language-server download failed"; fi; fi

plugins-update:
    @echo "=== Update plugins ==="; \
    source scripts/detect.sh; \
    if [ -n "{{ gh_proxy }}" ]; then \
        export GIT_CONFIG_COUNT=4; \
        export GIT_CONFIG_KEY_0="url.{{ gh_proxy }}https://github.com/.insteadOf"; \
        export GIT_CONFIG_VALUE_0="https://github.com/"; \
        export GIT_CONFIG_KEY_1="url.{{ gh_proxy }}https://github.com/.insteadOf"; \
        export GIT_CONFIG_VALUE_1="git@github.com:"; \
        export GIT_CONFIG_KEY_2="url.{{ gh_proxy }}https://github.com/.insteadOf"; \
        export GIT_CONFIG_VALUE_2="ssh://git@github.com/"; \
        export GIT_CONFIG_KEY_3="url.{{ gh_proxy }}https://github.com/.insteadOf"; \
        export GIT_CONFIG_VALUE_3="https://git::@github.com/"; \
    fi; \
    command -v vim >/dev/null 2>&1 && { if vim +PlugUpdate +qall 2>&1; then echo "  ✓ vim plugins updated"; else echo "  ✗ vim plugins update failed"; fi; }; \
    stash_dirty_nvim_plugins; \
    command -v nvim >/dev/null 2>&1 && { if bash scripts/progress.sh run "更新 nvim 插件（git）" nvim --headless "+Lazy! sync" +qa; then echo "  ✓ nvim plugins updated"; else echo "  ✗ nvim plugins update failed"; fi; }; \
    if [ -d ~/.tmux/plugins/tpm ]; then (cd ~/.tmux/plugins/tpm && git pull) 2>&1 && echo "  ✓ tpm updated" || echo "  ✗ tpm update failed"; else echo "  (tpm not installed — run 'just plugins')"; fi; \
    if [ -d ~/.tmux/plugins-manual/catppuccin ]; then (cd ~/.tmux/plugins-manual/catppuccin && git pull) 2>&1 && echo "  ✓ catppuccin updated" || echo "  ✗ catppuccin update failed"; else echo "  (catppuccin not installed — run 'just plugins')"; fi; \
    if [ -x ~/.tmux/plugins/tpm/bin/update_plugins ]; then \
        export TMUX_PLUGIN_MANAGER_PATH="${TMUX_PLUGIN_MANAGER_PATH:-$HOME/.tmux/plugins/}"; \
        tmux start-server 2>/dev/null || true; \
        tmux set-environment -g TMUX_PLUGIN_MANAGER_PATH "$TMUX_PLUGIN_MANAGER_PATH" 2>/dev/null || true; \
        ~/.tmux/plugins/tpm/bin/update_plugins all && echo "  ✓ tmux plugins updated" || echo "  ✗ tmux plugins update failed"; \
    fi; \
    if { source scripts/detect.sh && install_lua_ls; }; then echo "  ✓ lua-language-server updated"; else echo "  ✗ lua-language-server update failed"; fi

# ── AI agents（Claude Code + OpenCode + Plannotator）──
ai:
    @echo "=== Claude Code ==="; \
    source scripts/detect.sh; \
    if command -v claude >/dev/null 2>&1; then \
        echo "  ✓ claude (up to date)"; \
    else \
        ok=0; \
        if curl -fsSL --connect-timeout 8 --max-time 10 https://claude.ai/install.sh -o /tmp/claude-install.sh 2>/dev/null; then \
            if head -c 512 /tmp/claude-install.sh | grep -qiE '<html|<!doctype'; then \
                echo "  (claude.ai 被墙/地区限制，回退 GitHub releases)"; \
            elif bash /tmp/claude-install.sh; then \
                ok=1; echo "  ✓ claude-code installed (claude.ai/install.sh)"; \
            fi; \
            rm -f /tmp/claude-install.sh; \
        fi; \
        if [ "$ok" -ne 1 ]; then \
            cc_arch="$(uname -m)"; \
            case "$cc_arch" in x86_64|amd64) cc_arch=x64;; arm64|aarch64) cc_arch=arm64;; esac; \
            T=$(mktemp -d); \
            if is_msys2; then \
                cc_dest="$HOME/.local/bin"; mkdir -p "$cc_dest"; \
                bash scripts/ghdl.sh "$T/cc.zip" "anthropics/claude-code/releases/latest/download/claude-win32-${cc_arch}.zip" && \
                unzip -qo "$T/cc.zip" -d "$T" && cp -f "$T/claude.exe" "$cc_dest/" && echo "  ✓ claude-code installed (GitHub releases)" || echo "  ✗ claude-code download failed (GH_PROXY unreachable)"; \
            else \
                cc_os="$(uname -s)"; case "$cc_os" in Darwin) cc_os=darwin;; Linux) cc_os=linux;; *) cc_os="";; esac; \
                cc_dest="$HOME/.local/bin"; mkdir -p "$cc_dest"; \
                bash scripts/ghdl.sh "$T/cc.tgz" "anthropics/claude-code/releases/latest/download/claude-${cc_os}-${cc_arch}.tar.gz" && \
                tar xzf "$T/cc.tgz" -C "$cc_dest" && chmod +x "$cc_dest/claude" && echo "  ✓ claude-code installed (GitHub releases)" || echo "  ✗ claude-code download failed (GH_PROXY unreachable)"; \
            fi; \
            rm -rf "$T"; \
        fi; \
    fi; \
    echo "=== OpenCode ==="; \
    oc_latest="$(curl -fsSL --connect-timeout 10 --max-time 20 https://opencode.ai/update/api/latest/cli/npm 2>/dev/null | sed -n 's/.*"version":"\([^"]*\)".*/\1/p')"; \
    oc_have=""; \
    if command -v opencode >/dev/null 2>&1; then \
        oc_have="$(opencode --version 2>/dev/null | sed -E 's/^[^0-9]*//')"; \
    fi; \
    if [ -n "$oc_have" ] && { [ -z "$oc_latest" ] || [ "$oc_have" = "$oc_latest" ]; }; then \
        echo "  ✓ opencode ${oc_have} (up to date)"; \
    else \
        echo "  → opencode ${oc_have:-未安装} → ${oc_latest:-latest}（官方 install.sh，经 GH_PROXY）"; \
        bash scripts/progress.sh note "下载约 250MB，10-60s"; \
        if curl -fsSL --connect-timeout 15 --max-time 60 https://opencode.ai/v2/install \
              | PATH="$(pwd)/scripts/shims:$PATH" GH_PROXY="{{ gh_proxy }}" bash -s -- --no-modify-path; then \
            oc_new="$(opencode --version 2>/dev/null | sed -E 's/^[^0-9]*//')"; \
            echo "  ✓ opencode ${oc_new:-installed}"; \
        else \
            echo "  ✗ opencode install failed (opencode.ai / GH_PROXY unreachable)"; \
        fi; \
    fi; \
    echo "=== Plannotator ==="; \
    if command -v plannotator >/dev/null 2>&1; then \
        echo "  ✓ plannotator CLI (up to date)"; \
    else \
        os="$(uname -s)"; arch="$(uname -m)"; \
        case "$os" in Darwin) os=darwin;; Linux) os=linux;; MINGW*|MSYS*|CYGWIN*) os=win32;; *) os="";; esac; \
        case "$arch" in x86_64|amd64) arch=x64;; arm64|aarch64) arch=arm64;; esac; \
        bin="plannotator-${os}-${arch}"; \
        local_bin=plannotator; [ "$os" = win32 ] && { bin="${bin}.exe"; local_bin=plannotator.exe; }; \
        echo "  → 下载 latest ($bin)..."; \
        mkdir -p ~/.local/bin; \
        if bash scripts/ghdl.sh ~/.local/bin/"$local_bin" "backnotprop/plannotator/releases/latest/download/$bin"; then \
            expected="$(curl -fsSL --connect-timeout 15 "https://github.com/backnotprop/plannotator/releases/latest/download/$bin.sha256" 2>/dev/null | cut -d' ' -f1)"; \
            [ -n "$expected" ] || expected="$(curl -fsSL --connect-timeout 15 "https://gh-proxy.com/https://github.com/backnotprop/plannotator/releases/latest/download/$bin.sha256" 2>/dev/null | cut -d' ' -f1)"; \
            actual="$(sha256sum ~/.local/bin/"$local_bin" | cut -d' ' -f1)"; \
            if [ -n "$expected" ] && [ "$expected" = "$actual" ]; then \
                chmod +x ~/.local/bin/"$local_bin" && echo "  ✓ plannotator installed (checksum verified)"; \
            else \
                rm -f ~/.local/bin/"$local_bin"; echo "  ✗ plannotator checksum failed"; \
            fi; \
        else \
            rm -f ~/.local/bin/"$local_bin"; echo "  ✗ plannotator download failed (GH_PROXY unreachable)"; \
        fi; \
    fi; \
    if command -v claude >/dev/null 2>&1; then \
        if [ -n "{{ gh_proxy }}" ]; then \
            export GIT_CONFIG_COUNT=3; \
            export GIT_CONFIG_KEY_0="url.{{ gh_proxy }}https://github.com/.insteadOf"; \
            export GIT_CONFIG_VALUE_0="https://github.com/"; \
            export GIT_CONFIG_KEY_1="url.{{ gh_proxy }}https://github.com/.insteadOf"; \
            export GIT_CONFIG_VALUE_1="git@github.com:"; \
            export GIT_CONFIG_KEY_2="url.{{ gh_proxy }}https://github.com/.insteadOf"; \
            export GIT_CONFIG_VALUE_2="ssh://git@github.com/"; \
        fi; \
        if grep -q "plannotator@plannotator" "$HOME/.claude/plugins/installed_plugins.json" 2>/dev/null; then \
            echo "  ✓ plannotator Claude 插件已装（刷新走 just ai-update）"; \
        else \
            bash scripts/progress.sh note "首次安装需 clone plannotator marketplace（约 360MB，1-3 分钟）"; \
            timeout -k 10 120 claude plugin marketplace add backnotprop/plannotator --scope user </dev/null >/dev/null 2>&1 || true; \
            if bash scripts/progress.sh run "安装 plannotator 插件（clone marketplace）" \
                   timeout -k 10 300 claude plugin install plannotator@plannotator --scope user -y </dev/null; then \
                echo "  ✓ plannotator Claude 插件 installed"; \
            else \
                echo "  ✗ plannotator Claude 插件 install failed"; \
            fi; \
        fi; \
    fi

ai-update:
    @echo "=== Claude Code update ==="; \
    source scripts/detect.sh; \
    if command -v claude >/dev/null 2>&1; then \
        local_ver="$(claude --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1)"; \
        cc_arch="$(uname -m)"; \
        case "$cc_arch" in x86_64|amd64) cc_arch=x64;; arm64|aarch64) cc_arch=arm64;; esac; \
        if is_msys2; then cc_file="claude-win32-${cc_arch}.zip"; \
        else cc_os="$(uname -s)"; case "$cc_os" in Darwin) cc_os=darwin;; Linux) cc_os=linux;; *) cc_os="";; esac; cc_file="claude-${cc_os}-${cc_arch}.tar.gz"; fi; \
        latest_ver="$(github_latest_tag anthropics/claude-code "$cc_file")"; \
        if [ -z "$latest_ver" ]; then \
            echo "  ✗ 无法检测 claude-code 最新版本，跳过更新"; \
        elif [ "$local_ver" = "$latest_ver" ]; then \
            echo "  ✓ claude-code up to date ($local_ver)"; \
        else \
            echo "  → 更新 claude-code ($latest_ver) via GH_PROXY..."; \
            T=$(mktemp -d); \
            if is_msys2; then \
                cc_dest="$HOME/.local/bin"; mkdir -p "$cc_dest"; \
                bash scripts/ghdl.sh "$T/cc.zip" "anthropics/claude-code/releases/latest/download/$cc_file" && \
                unzip -qo "$T/cc.zip" -d "$T" && cp -f "$T/claude.exe" "$cc_dest/" && echo "  ✓ claude-code updated" || echo "  ✗ claude-code download failed (GH_PROXY unreachable)"; \
            else \
                cc_dest="$HOME/.local/bin"; mkdir -p "$cc_dest"; \
                bash scripts/ghdl.sh "$T/cc.tgz" "anthropics/claude-code/releases/latest/download/$cc_file" && \
                tar xzf "$T/cc.tgz" -C "$cc_dest" && chmod +x "$cc_dest/claude" && echo "  ✓ claude-code updated" || echo "  ✗ claude-code download failed (GH_PROXY unreachable)"; \
            fi; \
            rm -rf "$T"; \
        fi; \
    else \
        echo "  claude not installed — run 'just ai'"; \
    fi; \
    echo "=== OpenCode update ==="; \
    oc_latest="$(curl -fsSL --connect-timeout 10 --max-time 20 https://opencode.ai/update/api/latest/cli/npm 2>/dev/null | sed -n 's/.*"version":"\([^"]*\)".*/\1/p')"; \
    oc_have=""; \
    if command -v opencode >/dev/null 2>&1; then \
        oc_have="$(opencode --version 2>/dev/null | sed -E 's/^[^0-9]*//')"; \
    fi; \
    if [ -n "$oc_have" ] && { [ -z "$oc_latest" ] || [ "$oc_have" = "$oc_latest" ]; }; then \
        echo "  ✓ opencode ${oc_have} (up to date)"; \
    elif [ -z "$oc_have" ]; then \
        echo "  opencode not installed — run 'just ai'"; \
    else \
        echo "  → opencode ${oc_have} → ${oc_latest:-latest}（官方 install.sh，经 GH_PROXY）"; \
        bash scripts/progress.sh note "下载约 250MB，10-60s"; \
        if curl -fsSL --connect-timeout 15 --max-time 60 https://opencode.ai/v2/install \
              | PATH="$(pwd)/scripts/shims:$PATH" GH_PROXY="{{ gh_proxy }}" bash -s -- --no-modify-path; then \
            oc_new="$(opencode --version 2>/dev/null | sed -E 's/^[^0-9]*//')"; \
            echo "  ✓ opencode ${oc_new:-updated}"; \
        else \
            echo "  ✗ opencode update failed (opencode.ai / GH_PROXY unreachable)"; \
        fi; \
    fi; \
    echo "=== Plannotator update ==="; \
    if command -v plannotator >/dev/null 2>&1; then \
        os="$(uname -s)"; arch="$(uname -m)"; \
        case "$os" in Darwin) os=darwin;; Linux) os=linux;; MINGW*|MSYS*|CYGWIN*) os=win32;; *) os="";; esac; \
        case "$arch" in x86_64|amd64) arch=x64;; arm64|aarch64) arch=arm64;; esac; \
        bin="plannotator-${os}-${arch}"; \
        local_bin=plannotator; [ "$os" = win32 ] && { bin="${bin}.exe"; local_bin=plannotator.exe; }; \
        latest_hash="$(curl -fsSL --connect-timeout 15 "https://github.com/backnotprop/plannotator/releases/latest/download/$bin.sha256" 2>/dev/null | cut -d' ' -f1)"; \
        [ -n "$latest_hash" ] || latest_hash="$(curl -fsSL --connect-timeout 15 "https://gh-proxy.com/https://github.com/backnotprop/plannotator/releases/latest/download/$bin.sha256" 2>/dev/null | cut -d' ' -f1)"; \
        if [ -z "$latest_hash" ]; then \
            echo "  ✗ plannotator update check failed (GH_PROXY unreachable)"; \
        elif [ "$latest_hash" = "$(sha256sum ~/.local/bin/"$local_bin" | cut -d' ' -f1)" ]; then \
            echo "  ✓ plannotator up to date"; \
        else \
            echo "  → 下载新版本..."; \
            if bash scripts/ghdl.sh /tmp/plannotator-new "backnotprop/plannotator/releases/latest/download/$bin"; then \
                if [ "$latest_hash" = "$(sha256sum /tmp/plannotator-new | cut -d' ' -f1)" ]; then \
                    chmod +x /tmp/plannotator-new && mv /tmp/plannotator-new ~/.local/bin/"$local_bin" && echo "  ✓ plannotator updated (checksum verified)"; \
                else \
                    rm -f /tmp/plannotator-new; echo "  ✗ plannotator checksum failed"; \
                fi; \
            else \
                rm -f /tmp/plannotator-new; echo "  ✗ plannotator update failed"; \
            fi; \
        fi; \
    else \
        echo "  plannotator not installed — run 'just ai'"; \
    fi; \
    if command -v claude >/dev/null 2>&1; then \
        if [ -n "{{ gh_proxy }}" ]; then \
            export GIT_CONFIG_COUNT=3; \
            export GIT_CONFIG_KEY_0="url.{{ gh_proxy }}https://github.com/.insteadOf"; \
            export GIT_CONFIG_VALUE_0="https://github.com/"; \
            export GIT_CONFIG_KEY_1="url.{{ gh_proxy }}https://github.com/.insteadOf"; \
            export GIT_CONFIG_VALUE_1="git@github.com:"; \
            export GIT_CONFIG_KEY_2="url.{{ gh_proxy }}https://github.com/.insteadOf"; \
            export GIT_CONFIG_VALUE_2="ssh://git@github.com/"; \
        fi; \
        MP="$HOME/.claude/plugins/marketplaces/plannotator"; \
        if [ -d "$MP/.git" ]; then \
            if bash scripts/progress.sh run "刷新 plannotator marketplace（git fetch）" \
                   bash -c "cd '$MP' && timeout 300 git fetch --depth 1 origin main >/dev/null 2>&1 && git reset --hard origin/main >/dev/null 2>&1"; then \
                echo "  ✓ plannotator marketplace 已刷新"; \
            else \
                echo "  (marketplace 手动刷新失败，交给 claude 处理)"; \
            fi; \
        fi; \
        if bash scripts/progress.sh run "更新 plannotator Claude 插件" \
               timeout -k 10 300 claude plugin update plannotator@plannotator --scope user -y </dev/null; then \
            echo "  ✓ plannotator Claude 插件 updated"; \
        else \
            echo "  ✗ plannotator Claude 插件 update failed"; \
        fi; \
        if command -v opencode >/dev/null 2>&1; then \
            if bash scripts/progress.sh run "更新 plannotator OpenCode 插件" \
                   timeout -k 10 180 opencode plugin update </dev/null; then \
                echo "  ✓ plannotator OpenCode 插件 updated"; \
            else \
                echo "  (opencode 插件更新失败，跳过)"; \
            fi; \
        fi; \
        bash scripts/ai-plugin-clean.sh || true \
    fi

# ── gitmux（tmux git 分支状态；无 Windows 二进制，仅 Linux/macOS） ──
gitmux:
    @echo "=== gitmux ==="; \
    source scripts/detect.sh; \
    if is_msys2; then echo "  (Windows — gitmux 无二进制，跳过)"; exit 0; fi; \
    if command -v gitmux >/dev/null 2>&1; then echo "  ✓ gitmux"; exit 0; fi; \
    mkdir -p ~/.local/bin; \
    ver=""; \
    for u in "https://api.github.com/repos/arl/gitmux/releases/latest" "{{ gh_proxy }}https://api.github.com/repos/arl/gitmux/releases/latest"; do \
        ver="$(curl -fsSL --connect-timeout 5 --max-time 8 "$u" 2>/dev/null | grep -o '"tag_name": *"[^"]*"' | head -1 | cut -d'"' -f4)"; \
        [ -n "$ver" ] && break; \
    done; \
    if [ -z "$ver" ]; then echo "  ✗ gitmux version check failed"; exit 0; fi; \
    case "$(uname -m)" in x86_64) goarch=amd64;; arm64|aarch64) goarch=arm64;; *) goarch="$(uname -m)";; esac; \
    if is_macos; then asset="macOS_${goarch}"; else asset="linux_${goarch}"; fi; \
    curl -fL --connect-timeout 30 --max-time 300 "{{ gh_proxy }}https://github.com/arl/gitmux/releases/download/$ver/gitmux_${ver}_${asset}.tar.gz" -o /tmp/gitmux.tar.gz && \
    tar xzf /tmp/gitmux.tar.gz -C ~/.local/bin gitmux && rm -f /tmp/gitmux.tar.gz && echo "  ✓ gitmux $ver ($asset)" || echo "  ✗ gitmux"

gitmux-update:
    @echo "=== gitmux update ==="; \
    source scripts/detect.sh; \
    if is_msys2; then echo "  (Windows — gitmux 无二进制，跳过)"; exit 0; fi; \
    ver=""; \
    for u in "https://api.github.com/repos/arl/gitmux/releases/latest" "{{ gh_proxy }}https://api.github.com/repos/arl/gitmux/releases/latest"; do \
        ver="$(curl -fsSL --connect-timeout 5 --max-time 8 "$u" 2>/dev/null | grep -o '"tag_name": *"[^"]*"' | head -1 | cut -d'"' -f4)"; \
        [ -n "$ver" ] && break; \
    done; \
    if [ -z "$ver" ]; then echo "  ✗ gitmux version check failed"; exit 0; fi; \
    case "$(uname -m)" in x86_64) goarch=amd64;; arm64|aarch64) goarch=arm64;; *) goarch="$(uname -m)";; esac; \
    if is_macos; then asset="macOS_${goarch}"; else asset="linux_${goarch}"; fi; \
    curl -fL --connect-timeout 30 --max-time 300 "{{ gh_proxy }}https://github.com/arl/gitmux/releases/download/$ver/gitmux_${ver}_${asset}.tar.gz" -o /tmp/gitmux.tar.gz && \
    tar xzf /tmp/gitmux.tar.gz -C ~/.local/bin gitmux && rm -f /tmp/gitmux.tar.gz && echo "  ✓ gitmux $ver ($asset)" || echo "  ✗ gitmux update failed"

# ── Windows Terminal profile ──
wt-config: packages
    @echo "=== Windows Terminal profile ==="; \
    source scripts/detect.sh; \
    is_msys2 || { echo "Windows only."; exit 0; }; \
    command -v python >/dev/null 2>&1 || { echo "Python required. Run 'just packages' first."; exit 1; }; \
    python scripts/wt-add-profile.py; \
    python scripts/wt-add-themes.py
