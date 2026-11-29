# Bash 与 ble.sh

Bash 从 [~/.bash_profile](.bash_profile) 和 [~/.bashrc](.bashrc) 加载配置。日常修改集中在 [~/.config/bash/](.config/bash/)。

## 新机部署

运行任一桌面模式的 `./install.sh` 即可部署 Bash。首次安装 ble.sh 0.4 nightly 需要 `curl`、`tar` 和 `xz`。脚本会从官方 nightly 版本 下载至 `${XDG_DATA_HOME:-$HOME/.local/share}/blesh`，再次运行会沿用已安装的版本。

fzf、zoxide 和 Starship 需各自安装。缺少这些工具时，部署脚本会提示，Bash 会跳过对应的快捷键、目录导航或提示符设置。

## 修改配置

| 配置项 | 文件 |
|---|---|
| PATH、环境变量与别名 | [env.bash](.config/bash/env.bash) · [aliases.bash](.config/bash/aliases.bash) |
| zoxide 导航、fzf 快捷键与 Starship 提示符 | [navigation.bash](.config/bash/navigation.bash) · [fuzzy.bash](.config/bash/fuzzy.bash) · [prompt.bash](.config/bash/prompt.bash) |
| ble.sh 预加载、fzf 与 bash-preexec 集成 | [line-editor.bash](.config/bash/line-editor.bash) · [blesh/init.sh](.config/blesh/init.sh) |
| 命令历史 | [history.bash](.config/bash/history.bash) |

命令历史写入 `${XDG_STATE_HOME:-$HOME/.local/state}/bash/history`。如果目标文件不存在，首次部署会迁移旧的 `~/.bash_history`。两处都有记录时会保留原文件，可手动合并。
