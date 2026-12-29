# MyWorkEnv

Personal working environment powered by [chezmoi](https://chezmoi.io/).

Tested on MSYS2 (UCRT64/CLANG64), Ubuntu, Fedora, and macOS.

## Features

- Zsh with starship prompt
- Vim IDE with 35+ plugins (vim-plug, airline status bar)
- Tmux with TPM + catppuccin status bar
- Nerd Fonts (selective download)
- Cross-platform package management (pacman/apt/dnf/brew)
- AI coding agents (Claude Code + OpenCode + Plannotator)

## Quick Start

```bash
git clone https://github.com/1bool/MyWorkEnv.git
cd MyWorkEnv
./install.sh          # installs just, then full setup
```

> **国内网络**：默认会并发探测直连与镜像并选择最快的（缓存 30 分钟，见 `scripts/proxy.sh`）；直连可用时优先直连。要手工指定或锁定直连：
> ```bash
> export GH_PROXY=https://gh-proxy.com/  # 手工指定镜像（优先于自动探测结果）
> export GH_PROXY_LOCK=1                # 锁定不探测，完全按 GH_PROXY 的值
> export GH_PROXY=                      # 锁定直连（仅当本机另有代理）
> ```

## Just Recipes

| Command | What |
|---------|------|
| `just` / `just --list` | List all recipes |
| `just install` | Full install (idempotent, skips existing) |
| `just update` | Upgrade packages + dotfiles + plugins + fonts |
| `just bootstrap` | Essentials only (unzip, chezmoi, git) |
| `just packages` | System packages only |
| `just dotfiles` | Deploy dotfiles via chezmoi |
| `just fonts` | Download + install Nerd Fonts |
| `just plugins` | vim-plug + tmux TPM |
| `just msys2` | MSYS2 config (zsh shell, scripts, Claude) |
| `just migrate` | Remove legacy packages from old system |
| `just wt-config` | Add profile to Windows Terminal |
| `just ai` | Install AI agents (Claude Code + OpenCode + Plannotator) |
| `just fonts-update` | Force reinstall Nerd Fonts |

Update sub-recipes: `just packages-update`, `just dotfiles-update`, `just plugins-update`, `just bootstrap-update`, `just ai-update`

## Vim Key Bindings

| Key | Action |
|-----|--------|
| `<F6>` / `tf` | Toggle file explorer (NERDTree) |
| `<F7>` / `tt` | Toggle tag bar |
| `<F2>` | Toggle paste mode |
| `<C-p>` | Fuzzy file find (fzf) |
| `<leader>f` | Buffer list (fzf) |
| `gs` | Grep with ripgrep (Rg) |
| `<leader>*` | Search word under cursor |
| `gn` / `gp` | Next / previous buffer |
| `gx` | Close buffer |
| `gb` | Buffer explorer |
| `ge` | File explorer (netrw) |
| `K` | Man page for word under cursor |
| `<leader>b` | Toggle light/dark background |
| `<C-J/K/H/L>` | Navigate splits |
| `wK/J/H/L` | Resize splits |
| `<C-TAB>` / `<C-S-TAB>` | Next / previous buffer |
| `<C-X>` / `<S-Del>` | Cut to system clipboard |
| `<C-C>` / `<C-Insert>` | Copy to system clipboard |
| `<S-Insert>` / `<C-V>` | Paste from system clipboard |

## Tmux Key Bindings

| Key | Action |
|-----|--------|
| `Prefix r` | Reload config |
| `Prefix \|` | Split horizontal |
| `Prefix -` | Split vertical |
| `Alt-h/j/k/l` | Navigate panes |
| `Prefix h/l` | Previous / next window |
| `Prefix H/J/K/L` | Resize panes |

`Prefix` is `Ctrl-b`. Mouse enabled. Copy to system clipboard via `tmux-yank`.
