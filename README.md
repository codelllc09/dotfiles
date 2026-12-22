# dotfiles

Fedora 上的 Niri 与 GNOME 个人配置。两套桌面共用终端、编辑器和文件管理器，各工具的部署步骤与快捷键见对应的 README。

## 新机部署

先安装所需软件，再从 Git 仓库根目录运行 `./install.sh`。脚本会识别当前桌面。在 TTY 或 SSH 中可直接指定模式。

| 模式 | 命令 | 桌面配置与后续步骤 |
|---|---|---|
| Niri | `./install.sh niri` | [Niri 会话与快捷键](niri/README.md) · [Noctalia 顶栏与屏保](noctalia/README.md) · [Fcitx 5 与徐码](fcitx5/README.md) |
| GNOME | `./install.sh gnome` | [GNOME 快捷键与顶栏监控](gnome/README.md) · [Vicinae 启动器与剪贴板](vicinae/README.md) |
| 两套桌面并用 | `./install.sh all` | 安装上述两套桌面配置 |
| 只装输入法 | `./install.sh fcitx5` | [徐码部署、旧机词库迁移与更新](fcitx5/README.md) |
| 只装 VS Code 扩展 | `./install.sh vscode` | [CSV 原文阅读](vscode/README.md#csv-原文阅读) |

三种桌面模式都会部署下列共用工具。[WezTerm](wezterm/README.md) 和 [VS Code 界面补丁](vscode/README.md#界面补丁) 可另行部署。

| 用途 | 配置与操作指南 |
|---|---|
| 终端与 Shell | [kitty](kitty/README.md) · [与 WezTerm 的操作对照](kitty/.config/kitty/README.md) · [Bash 与 ble.sh](bash/README.md) |
| 编辑器 | [Emacs](emacs/README.md) · [Neovim](nvim/README.md) |
| 文件管理器 | [Dolphin](kde/README.md) · [Yazi](yazi/README.md) |

## 部署与维护约定

- 安装脚本为常规配置文件逐个创建符号链接。`.config/` 和 `.local/share/` 的目标位置分别由 `XDG_CONFIG_HOME` 与 `XDG_DATA_HOME` 决定。Fcitx 5 的个人配置通过 `apply`／`capture` 同步。
- 再次运行时，脚本会跳过已指向同一源文件的链接。遇到冲突会保留原文件，继续链接其他配置文件，最后列出冲突并返回退出码 1。切换模式会保留另一套桌面的配置。
- 修改已链接的配置文件后，用 `git status` 与 `git diff` 检查再提交。仓库只跟踪配置文件，可从 Git 历史恢复旧版。运行状态、缓存和个人数据留在本机。
- 添加工具时，按文件在主目录下的相对路径创建配置包，把配置文件加入 Git，并把包名加入 [install.sh](install.sh) 的对应列表。包顶层的 README 用于仓库导航。
