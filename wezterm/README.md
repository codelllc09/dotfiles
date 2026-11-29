# WezTerm

WezTerm 是可选终端。[wezterm.lua](.config/wezterm/wezterm.lua) 设置字体与键位，并加载工作区、窗格、Rime 与 agent 状态模块。主字体为 Maple Mono NF CN，斜体用 LXGW WenKai Mono，缺字回退至 Noto Sans Mono CJK SC。

## 单独部署

使用默认 XDG 路径时，可在仓库根目录用 GNU Stow 链接配置：

```bash
stow --no-folding --ignore='^README\.md$' -t "$HOME" wezterm
```

`./install.sh all` 会清理旧版部署留下的、仍指向本仓库 `wezterm/.wezterm.lua` 的 `~/.wezterm.lua` 符号链接。当前配置入口位于 `~/.config/wezterm/wezterm.lua`。

## 常用操作

- `Ctrl+Shift+O` 选择或创建工作区。[工作区指南](.config/wezterm/workspace.md)
- `Ctrl+Shift+X` 进入复制模式，`Ctrl+Shift+F` 搜索终端历史输出。[搜索与复制模式](.config/wezterm/copy-mode.md)
- 分割窗格、标签页和中文草稿窗的键位可查[与 kitty 的操作对照](../kitty/.config/kitty/README.md)。
