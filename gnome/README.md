# GNOME Shell

Fedora 44 的 GNOME Shell 50.4（Mutter）使用 Vicinae 启动应用、Gradia 标注截图、Astra Monitor 显示顶栏监控。从仓库根目录运行 `./install.sh gnome` 后，在 GNOME 会话恢复以下设置。

## 全局快捷键

先按 [Vicinae 部署指南](../vicinae/README.md) 安装启动器并启用服务，再运行 `~/.local/bin/gnome-shortcuts-restore`。[恢复脚本](.local/bin/gnome-shortcuts-restore) 会从 Flathub 补装 Gradia（本机版本 1.14.0），并将 GNOME 的自定义快捷键列表替换为以下三项。GNOME 50 的 `binding` 使用字符串，例如 `'<Super>r'`。

| 快捷键 | 动作 |
|---|---|
| `Super+R` | 打开 Vicinae |
| `Ctrl+Print` | 交互式截图，完成后进入 Gradia |
| `Ctrl+Alt+V` | 打开 Vicinae 剪贴板历史记录 |

## 顶栏监控

运行 `~/.local/bin/astra-monitor-restore` 安装 Astra Monitor 并导入 dconf。如果首次安装后未启用，注销并重新登录，再运行脚本。[恢复脚本](.local/bin/astra-monitor-restore) · [配置快照（v43 / EGO 62）](.config/gnome-extensions/astra-monitor.dconf)

顶栏以 20 px 曲线显示 CPU 与磁盘 I/O，内存显示百分比。剩余内存低于 1.5 GB 时图标变红。将鼠标悬停在 CPU 菜单的 User/System 上可查看 I/O wait，持续高于 5% 时可进一步检查磁盘 I/O。修改设置后，从仓库根目录保存配置快照：

```bash
dconf dump /org/gnome/shell/extensions/astra-monitor/ > gnome/.config/gnome-extensions/astra-monitor.dconf
```

## 大版本升级后

- Fedora 或 GNOME 升级后，按 [Dolphin 外观指南](../kde/README.md) 恢复窗口按钮。
- 本机中文输入使用 IBus 1.5.34-4.fc44 与 ibus-rime 1.6.0-2.fc44。Fedora 升级后，修改 ibus-rime 设置前，先在 Rime 菜单点“Sync data”同步用户词库。
