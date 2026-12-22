# kitty

kitty 是两套桌面的默认终端，使用 `splits` 布局。`./install.sh` 的三种桌面模式都部署 [kitty.conf](.config/kitty/kitty.conf)、[TERMINAL 环境变量](.config/environment.d/60-default-terminal.conf) 与 [XDG 默认终端](.config/xdg-terminals.list)。

本机为 kitty 0.51.1。Niri 下 `Super+T` 启动 `kitty --single-instance`，复用进程中的工作区。键位、Pi 多图和后台提醒见[与 WezTerm 的操作对照](.config/kitty/README.md)。

## 字体

安装 Maple Mono NF CN 作为主字体、LXGW WenKai Mono 作为斜体（本机使用 lxgw/LxgwWenKai v1.530）。字体可放在 `~/.local/share/fonts/`，其余缺字由 Fontconfig 补足。

## 升级后检查

1. 按 `Ctrl+Shift+F6` 查看实际加载的配置，按 `Ctrl+Shift+Enter` 向右分割、`Ctrl+Shift+E` 向下分割。[工作区、中文草稿窗与窗格操作](.config/kitty/workflow_keys.py)
2. 在窗格启动受监视的 agent，确认标签栏显示状态。每个 kitty 进程的快照保存在 `${XDG_STATE_HOME:-$HOME/.local/state}/kitty-herd/current.<pid>.json`，状态变化记录在同一目录的 `transitions.jsonl`。[标签栏](.config/kitty/tab_bar.py) · [agent 监视器](.config/kitty/agent_monitor.py)
3. 切换 Rime 中英文模式，确认标签栏徽章与光标颜色随之改变。kitty 读取 `$XDG_RUNTIME_DIR/rime-mode`，缺少文件时显示 `·`。徐码提供 `lua/codelllc09/mode_hint.lua`，拼音个人补丁也会加载它。[输入法监视器](.config/kitty/terminal_watcher.py) · [Rime 部署](../fcitx5/README.md)
