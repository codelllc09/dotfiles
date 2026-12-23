# WezTerm

[同一份配置](.config/wezterm/wezterm.lua)按[运行平台](https://wezterm.org/config/lua/wezterm/target_triple.html)选择字体和辅助脚本。2026-12-23 验证了以下版本。

| 平台 | WezTerm | 字体 |
|---|---|---|
| Fedora 45 · Niri 26.04 | [`20261221_020340_d3ea91de`](https://github.com/wezterm/wezterm/commit/d3ea91de7c80dbf1d4833c1e636ca4c9efe42630) | Maple Mono NF CN，斜体用 LXGW WenKai Mono，缺字回退到 Noto Sans Mono CJK SC |
| Windows 11 | [`20261215-145125-d8534fdf`](https://github.com/wezterm/wezterm/commit/d8534fdfc9c359c2053c0cc331fadabfaf2570f9) | Maple Mono NF CN，缺字回退到微软雅黑 |

## Linux 部署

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

## Windows 部署

将[配置目录](.config/wezterm)内的 `*.lua`、`*.ps1` 放到 [`%USERPROFILE%\.config\wezterm`](https://wezterm.org/config/files.html)。也可先在仓库根目录用 PowerShell 试运行。

```powershell
$config = (Resolve-Path -LiteralPath .\wezterm\.config\wezterm\wezterm.lua).Path
wezterm.exe --config-file $config start --always-new-process
```

- [默认 shell](.config/wezterm/wezterm.lua) 优先使用 Microsoft Store 稳定版 PowerShell，再查找用户安装目录、系统安装目录和 `PATH` 中的独立版 `pwsh.exe`。均不可用时启动系统 `cmd.exe`。版本探测结果在进程内缓存，更换安装后重启 WezTerm。
- 工作区选择器和草稿窗仍需 `PATH` 中的 PowerShell 7。[草稿窗](.config/wezterm/composer.ps1)在 `%TEMP%` 创建临时文件，用 `EDITOR` 指定的编辑器打开，默认 `nvim.exe`。保存退出后回填原窗格，默认不发送回车。
- Windows 的重绘上限为 120 FPS，小块输出不等待合并。用 `Esc` 关闭工作区选择器后停止额外轮询。
- Agent 监视器每轮查询一个窗格，窗格越多，同一窗格的刷新间隔越长。状态写入 `%LOCALAPPDATA%\wezterm-herd`，通知由 WezTerm 发送。
- Pi 1.10.0 配合 pi-img-paste 0.2.0 实测可连续粘贴三图。已核对 Kitty 图像放置记录及提交时的附件顺序。

### 小狼毫（可选）

将 [wezterm_mode.lua](.config/wezterm/weasel/wezterm_mode.lua) 放入小狼毫用户目录的 `lua` 子目录。在各方案的 `*.custom.yaml` 中将下列对应项合入 `patch:`，然后重新部署小狼毫。

| 方案 | 补丁 |
|---|---|
| 朙月拼音 `luna_pinyin` | `"engine/processors/@before 0": lua_processor@*wezterm_mode` |
| 徐码 `xuma_L`，仅当首项是 `lua_processor@*codelllc09/mode_hint` | `"engine/processors/@0": lua_processor@*wezterm_mode` |

在小狼毫 0.17.4（Rime 1.13.1）上，脚本按 [client_app](https://github.com/rime/weasel/blob/0.17.4/RimeWithWeasel/RimeWithWeasel.cpp#L462-L488) 筛选 WezTerm 会话，只将输入模式写入 `%LOCALAPPDATA%\wezterm-rime-mode`。

焦点标签显示 `◆` 繁中、`◇` 简中、`a` 英文、`A` 英文且 Caps Lock 开启，光标同步变色。无有效状态时显示 `·`。切回已有窗口后，首个按键会刷新状态。用系统快捷键切到其他输入法时，可能保留上次状态。

## 升级后检查

- 运行 `wezterm --version` 和 `wezterm show-keys`，再新开窗口检查配置错误。当前 nightly 使用 `config.mouse_scroll_alternate_buffer_emulation = 2`。在未开启鼠标上报的备用屏幕中，滚轮每格发送两次对应方向键。普通屏幕的滚动倍率另由 `WHEEL_V_FACTOR` 控制。
- Windows 顶部标签栏集成窗口按钮，优先显示自定义标题，并显示[分屏布局图标](.config/wezterm/pane_layout.lua)。Linux 使用底部单行栏，显示 `TABn` 和程序图标。

## 常用操作

- `Ctrl+Shift+O` 选择或创建工作区，`Ctrl+Shift+I` 打开草稿窗。[工作区指南](.config/wezterm/workspace.md)
- `Ctrl+Shift+X` 进入复制模式，`Ctrl+Shift+F` 搜索终端历史输出。[搜索与复制模式](.config/wezterm/copy-mode.md)
- Linux 分屏、中文草稿、Pi 多图粘贴与后台提醒见[与 kitty 的操作对照](../kitty/.config/kitty/README.md)。
