# Vicinae

GNOME 使用 Vicinae 0.29.2 启动应用、搜索和查看剪贴板历史记录。[GNOME 快捷键](../gnome/README.md) 由桌面包恢复。

## 新机部署

1. 从 Fedora 的 Terra 软件源安装 Vicinae，在 dotfiles 仓库根目录运行 `./install.sh gnome` 或 `./install.sh all`。
2. 若同一账号也用 Niri，Fedora 的 `vicinae.service` 默认跟随 `graphical-session.target`。用 `systemctl --user edit vicinae.service` 将下列条件加入本机的 `vicinae.service.d/override.conf`。手动编辑该文件后需运行 `systemctl --user daemon-reload`。

```ini
[Unit]
ConditionEnvironment=!XDG_CURRENT_DESKTOP=niri
```

3. 在 GNOME 会话运行 `systemctl --user enable --now vicinae.service`。剪贴板与窗口切换需要 GNOME Shell 扩展 `vicinae@dagimg-dot`。运行下列命令安装，注销再登录后在 Extensions 启用。

```bash
curl -fsSL -o /tmp/vicinae-ext.zip 'https://github.com/vicinaehq/gnome-extension/releases/latest/download/vicinae%40dagimg-dot.shell-extension.zip' \
  && gnome-extensions install --force /tmp/vicinae-ext.zip
```

## 设置与搜索命令

[settings.json](.config/vicinae/settings.json) 通过 `imports` 加载 [dotfiles.json](.config/vicinae/dotfiles.json)，默认关闭系统信息遥测、打开紧凑模式并隐藏时钟。在图形界面保存时会原子替换 `settings.json`，其中的配置值优先。剪贴板、索引与主题由应用管理。新机从商店重装 Process Manager、Systemd 和 Kill Port。

在启动器输入 `\gh` 搜 GitHub、`\bili` 搜 Bilibili、`\tr` 翻译，或用 `\cheat`／`\cht` 查命令速查表。[脚本目录](.local/share/vicinae/scripts/)
