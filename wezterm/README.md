# WezTerm

WezTerm 是可选终端。2026-12-23 在 Fedora 45、Niri 26.04 上核对 [nightly `20261221_020340_d3ea91de`](https://github.com/wezterm/wezterm/commit/d3ea91de7c80dbf1d4833c1e636ca4c9efe42630)。[主配置](.config/wezterm/wezterm.lua) 使用 Maple Mono NF CN，斜体用 LXGW WenKai Mono，缺字回退至 Noto Sans Mono CJK SC。

## 单独部署

`./install.sh` 的桌面模式部署 kitty。首次单独部署 WezTerm 时，在仓库根目录用 Bash 逐个链接文件。已有同名项会报错并保留。

```bash
target="${XDG_CONFIG_HOME:-$HOME/.config}/wezterm"
mkdir -p "$target"
ln -s -t "$target" -- "$PWD"/wezterm/.config/wezterm/*.{lua,sh,md}
```

使用默认 XDG 路径且装有 GNU Stow 时，也可改用下列命令。

```bash
stow --no-folding --ignore='^README\.md$' -t "$HOME" wezterm
```

默认入口为 `~/.config/wezterm/wezterm.lua`。`XDG_CONFIG_HOME` 应留作未设置或指向绝对路径。若导出为空字符串，此版会按相对路径 `wezterm/wezterm.lua` 查找。可用 `WEZTERM_LOG=config=trace wezterm show-keys` 查看查找路径。

`./install.sh all` 对 WezTerm 仅清理仍指向本仓库旧路径 `wezterm/.wezterm.lua` 的 `~/.wezterm.lua` 符号链接。

## 升级后检查

- 运行 `wezterm --version` 和 `wezterm show-keys`，再新开窗口检查配置错误。当前 nightly 使用 `config.mouse_scroll_alternate_buffer_emulation = 2`。在未开启鼠标上报的备用屏幕中，滚轮每格发送两次对应方向键。普通屏幕的滚动倍率另由 `WHEEL_V_FACTOR` 控制。
- 分屏正常，但标签栏缺少布局图标。[主配置](.config/wezterm/wezterm.lua) 调用 `pane_layout.glyph`，[布局模块](.config/wezterm/pane_layout.lua) 导出的是 `layout_glyph`。

## 常用操作

- `Ctrl+Shift+O` 选择或创建工作区，选择器依赖 LuaJIT。[工作区指南](.config/wezterm/workspace.md)
- `Ctrl+Shift+X` 进入复制模式，`Ctrl+Shift+F` 搜索终端历史输出。[搜索与复制模式](.config/wezterm/copy-mode.md)
- 分屏、中文草稿、Pi 多图粘贴与后台提醒见[与 kitty 的操作对照](../kitty/.config/kitty/README.md)。
